/**
 * Neovim Context Bridge (pi extension)
 *
 * 让 pi 读取"活着的 nvim"的上下文：未保存 buffer、光标位置、visual 选区、
 * LSP 诊断、quickfix。数据来自 nvim 侧的 lua/lua/ask_agent/bridge.lua（dotfiles 里），
 * 它把 RPC socket 登记在 ~/.cache/nvim/pi-ctx/<pid>.json。
 *
 * 绑定实例：`/nvim-pin`（手动选）。未 pin 时若只有一个候选会自动绑定。
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";
import { execFile } from "node:child_process";
import { mkdir, readdir, readFile, rename, unlink, writeFile } from "node:fs/promises";
import * as net from "node:net";
import * as os from "node:os";
import * as path from "node:path";

type Instance = {
	pid: number;
	sock: string;
	cwd: string;
	name?: string;
	file?: string;
	ts: number;
};

const CACHE_ROOT = process.env.XDG_CACHE_HOME || path.join(os.homedir(), ".cache");
const REG_DIR = path.join(CACHE_ROOT, "nvim", "pi-ctx");
/** nvim 侧 lua/ask_agent/init.lua 往里写问题；本扩展在此监听 */
const ASK_DIR = path.join(CACHE_ROOT, "pi-agent", "ask");
const PID = process.pid;
const ASK_SOCK = path.join(ASK_DIR, `${PID}.sock`);
const ASK_REG = path.join(ASK_DIR, `${PID}.json`);
/** nvim 侧 lua/ask_agent/prompt.lua 把回答写在这里（原子 rename）；本扩展读完即删 */
const ANSWERS_DIR = path.join(CACHE_ROOT, "ask-agent", "answers");
/**
 * 这个 pi 是被 ACP/RPC 客户端（codecompanion 经 pi-acp 用 `pi --mode rpc` 拉起）托管的吗？
 * 是的话会话归那个客户端所有：往这里 sendUserMessage，回复只会流向它，
 * 不会出现在 nvim 里 —— 登记时标出来，让 nvim 侧默认跳过（backends/init.lua 的 avoid）。
 */
const EMBEDDED = process.argv.some((a, i, argv) => a === "--mode" && argv[i + 1] === "rpc");
/**
 * rex 的终端 block 与 session：跑在 rex 分屏里时才有，nvim 侧据 block 定位这个实例
 * 在地图上的格子。session 常常缺（嵌入/嵌套的编辑器只继承 block），所以只要求 block。
 */
const REX_BLOCK = process.env.REX_BLOCK;
const REX_SESSION = process.env.REX_SESSION;

/** nvim 的 context.capture 抓下来的锚点（结构见 lua/ask_agent/context.lua） */
type AnchorPayload = {
	cwd?: string;
	root?: string;
	/** 相对 root 的路径；有它就不用 cwd 相对路径 */
	rel?: string;
	branch?: string;
	tab?: number;
	path?: string;
	/** 非文件 buffer 的 scheme（codediff://、fugitive:// …） */
	virtual?: string;
	bufname?: string;
	/** 从 diff 里抽出来的临时文件 */
	snapshot?: string;
	line?: number;
	col?: number;
	filetype?: string;
	modified?: boolean;
	visual?: { start_line: number; end_line: number; lines?: string[]; clipped?: boolean };
	selection?: { start_line: number; end_line: number; lines?: string[]; clipped?: boolean };
	context?: { start_line: number; end_line: number; lines?: string[]; clipped?: boolean };
	diagnostics?: { line?: number; severity?: string; source?: string; message?: string }[];
	/** 项目概览摘要（project-overview.nvim 提供），"这是什么项目" */
	digest?: string;
};

type AskPayload = {
	/** 问题正文（新协议里不含上下文块，块由本扩展按 anchor 渲染） */
	text?: string;
	/**
	 * nvim 生成的、不透明的任务 id：结束一轮时原样带回（bridge 的 action=result），
	 * 让问题和答案配对，不必解析 transcript。旧协议没有这个字段。
	 */
	task_id?: string;
	/** 旧协议：问题正文 + 锚点，由本扩展拼装 */
	prompt?: string;
	anchor?: AnchorPayload;
};

/** 一条 assistant 消息里的可见文本（content 可能是字符串或 part 数组） */
function assistantText(message: any): string | undefined {
	if (!message || message.role !== "assistant") return undefined;
	const content = message.content;
	if (typeof content === "string") return content;
	if (!Array.isArray(content)) return undefined;
	const text = content
		.filter((p: any) => p?.type === "text" && typeof p.text === "string")
		.map((p: any) => p.text)
		.join("");
	return text === "" ? undefined : text;
}

/**
 * 把结构化锚点渲染成 <nvim-context> 块（可能带 <project-overview>）。
 * 与 lua/ask_agent/message.lua 的 M.block 保持同一格式：锚点走协议字段，
 * 排版只在这里和那里各一份。
 */
function renderBlock(a: AnchorPayload): string {
	const out: string[] = [];
	if (typeof a.digest === "string" && a.digest.trim() !== "") {
		out.push("<project-overview>", ...a.digest.replace(/\n+$/, "").split("\n"), "</project-overview>", "");
	}
	const where: string[] = [];
	if (a.rel) where.push(`${a.rel}:${a.line ?? 1}`);
	else if (a.path) where.push(`${a.path}:${a.line ?? 1}`);
	else if (a.virtual) where.push(a.bufname ?? a.virtual + "://");
	else where.push("<无文件名>");
	if (a.snapshot) where.push(`a diff snapshot of ${a.snapshot}`);
	if (a.branch) where.push(`branch ${a.branch}`);
	if (a.tab) where.push(`tab ${a.tab}`);
	if (a.modified) where.push("unsaved");

	out.push(`<nvim-context ${where.join(" · ")}>`);
	if (a.cwd) out.push(`cwd: ${a.cwd}`);
	if (a.root) out.push(`root: ${a.root}`);
	if (a.snapshot) {
		out.push("note: that path is a copy extracted for a diff, not the file in the project — read it, don't edit it");
	}
	if (a.diagnostics && a.diagnostics.length > 0) {
		out.push("diagnostics:");
		for (const d of a.diagnostics) {
			out.push(`  ${d.source ?? "lsp"}:${d.line ?? 0}: ${d.severity ?? "warn"}: ${d.message ?? ""}`);
		}
	}
	const fence = a.filetype && a.filetype !== "" ? a.filetype : "";
	if (a.context && (a.context.lines?.length ?? 0) > 0) {
		out.push(
			`context (lines ${a.context.start_line}-${a.context.end_line}${a.context.clipped ? ", clipped" : ""}):`,
		);
		out.push("```" + fence, ...(a.context.lines ?? []), "```");
	}
	const sel = a.visual ?? a.selection;
	if (sel && (sel.lines?.length ?? 0) > 0) {
		out.push(`selection ${sel.start_line}-${sel.end_line}${sel.clipped ? " (clipped)" : ""}:`);
		out.push("```" + fence, ...(sel.lines ?? []), "```");
	}
	out.push("</nvim-context>");
	return out.join("\n");
}

async function instances(): Promise<Instance[]> {
	let names: string[];
	try {
		names = await readdir(REG_DIR);
	} catch {
		return [];
	}
	const out: Instance[] = [];
	for (const name of names) {
		if (!name.endsWith(".json")) continue;
		try {
			const entry = JSON.parse(await readFile(path.join(REG_DIR, name), "utf8"));
			if (typeof entry?.sock === "string") out.push(entry as Instance);
		} catch {
			// 半写入 / 残留文件，忽略
		}
	}
	return out.sort((a, b) => (b.ts ?? 0) - (a.ts ?? 0));
}

/** 调 nvim 侧 ask_agent.bridge.handle(base64(json))；socket 死了就抛错 */
function rpc<T = any>(sock: string, request: Record<string, unknown>, timeoutMs = 8000): Promise<T> {
	const b64 = Buffer.from(JSON.stringify(request), "utf8").toString("base64");
	const expr = `v:lua.require("ask_agent.bridge").handle("${b64}")`;
	return new Promise<T>((resolve, reject) => {
		execFile(
			"nvim",
			["--server", sock, "--remote-expr", expr],
			{ timeout: timeoutMs, maxBuffer: 32 * 1024 * 1024 },
			(err, stdout, stderr) => {
				if (err) {
					const msg = String(stderr || err.message || "").trim();
					reject(new Error(msg || "nvim rpc failed"));
					return;
				}
				try {
					resolve(JSON.parse(stdout.trim()) as T);
				} catch {
					reject(new Error(`unexpected nvim reply: ${stdout.slice(0, 300)}`));
				}
			},
		);
	});
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

type PromptRequest = {
	method: "select" | "confirm" | "input" | "editor";
	title: string;
	message?: string;
	options?: string[];
	placeholder?: string;
	/** nvim 侧用它决定卡片何时自行消失（agent 先超时，文件绝不后写） */
	timeout?: number;
};

type PromptAnswer = { value?: string; confirmed?: boolean; cancelled?: boolean };

function answerPath(id: string): string {
	return path.join(ANSWERS_DIR, `${id.replace(/[^A-Za-z0-9_.-]/g, "_")}.json`);
}

/**
 * 让用户在他自己的 nvim 里回答（浮窗卡片）。
 *
 * 这里只是在等一个文件：卡片怎么画、用户多久回来，都与 agent 无关。等待期间
 * 不阻塞 pi 的其它工作之外的东西 —— 这是"agent 停下来问"，本来就要停。
 */
async function askNvim(
	instance: Instance,
	req: PromptRequest,
	timeoutMs: number,
	signal?: AbortSignal,
): Promise<PromptAnswer> {
	const id = `pi-${PID}-${Date.now().toString(36)}-${Math.random().toString(16).slice(2, 8)}`;
	const asked = await rpc<{ ok: boolean; error?: string }>(instance.sock, { action: "prompt", id, ...req }, 8000);
	if (asked?.ok === false) throw new Error(asked.error ?? "nvim refused the prompt");
	const file = answerPath(id);
	const deadline = Date.now() + timeoutMs;
	while (Date.now() < deadline) {
		if (signal?.aborted) {
			await rpc(instance.sock, { action: "answer", id, cancelled: true }, 4000).catch(() => {});
			throw new Error("cancelled");
		}
		let body: { answer?: PromptAnswer } | undefined;
		try {
			body = JSON.parse(await readFile(file, "utf8"));
		} catch {
			body = undefined;
		}
		if (body) {
			await unlink(file).catch(() => {});
			return body.answer ?? {};
		}
		await sleep(120);
	}
	throw new Error("the user did not answer in time");
}

function label(i: Instance): string {
	const f = i.file ? ` (${i.file})` : "";
	return `pid ${i.pid} · ${i.cwd}${f}`;
}

export default function nvimContextExtension(pi: ExtensionAPI) {
	let pinned: Instance | undefined;

	// ---- 反向通道：nvim 浮窗 (`<leader>aq`) 把「问题 + 锚点」发进来 ----
	let inbox: net.Server | undefined;
	let busy = false;
	/** 发出、但还没把答案带回 nvim 的任务（按发送时间先进先出） */
	let pending: { task_id: string; at: number }[] = [];
	/** 当前这一轮里最后一条 assistant 文本，`agent_start` 清空 */
	let runText: string | undefined;
	/** 这一轮何时开始：只认开始之后才发出的任务，避免把上一轮的答案记到新问题上 */
	let runStartedAt = 0;

	async function handleAsk(line: string, socket: net.Socket): Promise<void> {
		let payload: AskPayload;
		try {
			payload = JSON.parse(line) as AskPayload;
		} catch {
			socket.write(JSON.stringify({ ok: false, error: "bad json" }) + "\n");
			return;
		}
		try {
			// 正文是问题（旧协议是整条渲染好的消息）；上下文块按结构化锚点在这里渲染，
			// 这样 agent 的 transcript 里问题本身是干净的。
			const question =
				typeof payload.text === "string" ? payload.text : (payload.prompt ?? "").trim() || "(空问题)";
			const block = payload.anchor ? renderBlock(payload.anchor) : "";
			const text = block ? `${question}\n\n${block}` : question;
			if (typeof payload.task_id === "string" && payload.task_id !== "") {
				pending.push({ task_id: payload.task_id, at: Date.now() });
			}
			// busy 时当跟进消息排队，避免打断当前工具链
			await pi.sendUserMessage(text, busy ? { deliverAs: "followUp" } : undefined);
			socket.write(JSON.stringify({ ok: true }) + "\n");
		} catch (e) {
			socket.write(JSON.stringify({ ok: false, error: e instanceof Error ? e.message : String(e) }) + "\n");
		}
	}

	/**
	 * 重写登记文件：`busy` 是 nvim 判断“这一轮还在跑”的唯一依据 —— 没有它，
	 * 每个 pi 实例永远被看成 idle，面板里的任务就永远停在运行态。
	 * 先写临时文件再 rename，免得 nvim 读到写了一半的 JSON。
	 */
	async function writeRegistry(): Promise<void> {
		const tmp = `${ASK_REG}.tmp`;
		try {
			const entry = {
				pid: PID,
				sock: ASK_SOCK,
				cwd: process.cwd(),
				ts: Math.floor(Date.now() / 1000),
				embedded: EMBEDDED,
				busy,
				// 跑在 rex 里时把所在 block 一起登记：nvim 侧据此把这个实例映射到终端
				// 分屏里的具体位置（浮窗地图选目标用）。
				rex: REX_BLOCK ? { block: REX_BLOCK, session: REX_SESSION } : undefined,
			};
			await writeFile(tmp, JSON.stringify(entry));
			await rename(tmp, ASK_REG);
		} catch {
			// 登记失败只是让 nvim 看不见这个实例，绝不打断 session。整个构造也放在
			// try 里：这里抛出的任何错误都会顺着 agent_start 变成未捕获异常，直接
			// 结束用户的 pi 进程。
		}
	}

	async function startInbox(): Promise<void> {
		await mkdir(ASK_DIR, { recursive: true });
		// 清理已死实例的登记文件
		for (const name of await readdir(ASK_DIR).catch(() => [] as string[])) {
			if (!name.endsWith(".json")) continue;
			const file = path.join(ASK_DIR, name);
			try {
				const entry = JSON.parse(await readFile(file, "utf8"));
				if (typeof entry?.pid === "number") process.kill(entry.pid, 0);
			} catch {
				await unlink(file).catch(() => {});
			}
		}
		await unlink(ASK_SOCK).catch(() => {});
		inbox = net.createServer((socket) => {
			let buffer = "";
			socket.setEncoding("utf8");
			socket.on("error", () => {});
			socket.on("data", (chunk: string) => {
				buffer += chunk;
				let idx: number;
				while ((idx = buffer.indexOf("\n")) >= 0) {
					const line = buffer.slice(0, idx);
					buffer = buffer.slice(idx + 1);
					if (line.trim()) void handleAsk(line, socket);
				}
			});
		});
		await new Promise<void>((resolve, reject) => {
			inbox!.once("error", reject);
			inbox!.listen(ASK_SOCK, () => resolve());
		});
		await writeRegistry();
	}

	async function stopInbox(): Promise<void> {
		if (heartbeat) {
			clearInterval(heartbeat);
			heartbeat = undefined;
		}
		inbox?.close();
		inbox = undefined;
		await unlink(ASK_REG).catch(() => {});
		await unlink(ASK_SOCK).catch(() => {});
	}

	/**
	 * 登记文件可能被别处清掉（清理脚本、手滑 rm、崩溃清理），而 socket 还活着：那样 nvim
	 * 就再也看不见这个实例，直到它跑完一轮。心跳把它重新写回来，代价是每 30 秒一个
	 * 几百字节的文件 —— 比"面板里凭空少一个 agent"便宜得多。
	 * `.catch` 不是多余的：裸的 `void writeRegistry()` 一旦 reject 就是未捕获异常，
	 * 会直接把 pi 带走。
	 */
	const refresh = () => void writeRegistry().catch(() => {});
	let heartbeat: ReturnType<typeof setInterval> | undefined;

	pi.on("session_start", async () => {
		try {
			await startInbox();
			if (!heartbeat) {
				heartbeat = setInterval(refresh, 30_000);
			}
		} catch (e) {
			// socket 起不来不该阻断 session
			console.error(`[nvim-context] inbox failed: ${e instanceof Error ? e.message : String(e)}`);
		}
	});
	pi.on("session_shutdown", async () => {
		await stopInbox();
	});
	pi.on("agent_start", () => {
		busy = true;
		runText = undefined;
		runStartedAt = Date.now();
		refresh();
	});
	// 收集中间消息：最后一轮的 assistant 文本就是这个任务的答案
	pi.on("message_end", (event: any) => {
		const text = assistantText(event?.message);
		if (text !== undefined) runText = text;
	});
	// 一轮结束：把答案交回原来的 nvim 实例。失败只是没有记录，从不打断 agent。
	pi.on("agent_end", async (event: any) => {
		const idx = pending.findIndex((p) => p.at <= runStartedAt);
		if (idx < 0) return;
		// `agent_end.messages` 是本轮的权威消息，优先用它；没有就退回 message_end 攒下的
		const messages: any[] = Array.isArray(event?.messages) ? event.messages : [];
		let text = runText;
		for (const message of messages) {
			const candidate = assistantText(message);
			if (candidate !== undefined) text = candidate;
		}
		const [done] = pending.splice(idx, 1);
		// 没有 assistant 文本也要把“这轮结束了”交回去：nvim 靠它把任务收尾，
		// 否则那一行会一直转圈（答案为空时 results 只是不存文本）
		text = text ?? "";
		try {
			const inst = await resolve();
			if (!inst) {
				// 没有实例可送：留着，下一轮再试（答案总比没有强）
				pending.splice(idx, 0, done);
				return;
			}
			const reply = await rpc<{ ok?: boolean; error?: string }>(
				inst.sock,
				// history caps it anyway; this only keeps the RPC small
				{ action: "result", task_id: done.task_id, text: text.slice(0, 20000), ts: Date.now() },
				8000,
			);
			// `ok=false` is the normal answer when the user did not opt into results
			if (reply?.ok === false && reply.error && !reply.error.includes("disabled")) {
				console.error(`[nvim-context] result rejected: ${reply.error}`);
			}
		} catch (e) {
			// nvim 关了/重启了：这条答案就没了，但别把它算到下一个任务头上
			console.error(`[nvim-context] result not delivered: ${e instanceof Error ? e.message : String(e)}`);
		}
	});
	pi.on("agent_settled", () => {
		busy = false;
		refresh();
	});

	async function pickInteractive(ctx: any): Promise<Instance | undefined> {
		const list = await instances();
		if (list.length === 0) {
			ctx.ui.notify(`没有发现活着的 nvim（${REG_DIR} 为空）`, "warning");
			return undefined;
		}
		const items = list.map(label);
		const choice = await ctx.ui.select("选择 nvim 实例", items);
		if (!choice) return undefined;
		const idx = items.indexOf(choice);
		return idx >= 0 ? list[idx] : undefined;
	}

	/** 未 pin 时的兜底：cwd 匹配优先，多个歧义就报错 */
	async function resolve(): Promise<Instance | undefined> {
		if (pinned) return pinned;
		const list = await instances();
		const cwd = process.cwd();
		const exact = list.filter((i) => i.cwd === cwd);
		if (exact.length === 1) {
			pinned = exact[0];
			return pinned;
		}
		const related = list.filter((i) => cwd.startsWith(i.cwd) || i.cwd.startsWith(cwd));
		if (related.length === 1) {
			pinned = related[0];
			return pinned;
		}
		if (list.length === 1) {
			pinned = list[0];
			return pinned;
		}
		return undefined;
	}

	async function needInstance(): Promise<{ instance?: Instance; error?: string }> {
		const found = await resolve();
		if (found) return { instance: found };
		const list = await instances();
		if (list.length === 0) {
			return {
				error: `没有发现活着的 nvim 实例（登记目录 ${REG_DIR}）。请先在 nvim 里打开文件（启动时会自动开 RPC socket）。`,
			};
		}
		return {
			error: [
				"有多个 nvim 实例，无法确定读哪一个。请先用 /nvim-pin 选择：",
				...list.map((i) => `- ${label(i)}`),
			].join("\n"),
		};
	}

	function formatLines(lines: string[], from: number): string {
		const width = String(from + lines.length - 1).length;
		return lines
			.map((l, i) => `${String(from + i).padStart(width, " ")}  ${l}`)
			.join("\n");
	}

	const params = Type.Object({
		action: Type.Union(
			[
				Type.Literal("state"),
				Type.Literal("buffer"),
				Type.Literal("diagnostics"),
				Type.Literal("quickfix"),
				Type.Literal("list"),
				Type.Literal("project"),
			],
			{
				description:
					"state=光标/选区/最近文件, buffer=代码内容, diagnostics=LSP, quickfix=列表, list=所有 nvim 实例, project=项目概览摘要（规模/目录/热点/构建，~400 token）",
			},
		),
		path: Type.Optional(Type.String({ description: "buffer 动作的文件路径（相对 nvim cwd 或绝对）；省略=当前 buffer" })),
		from: Type.Optional(Type.Number({ description: "buffer 动作起始行（1-based）" })),
		to: Type.Optional(Type.Number({ description: "buffer 动作结束行（含）" })),
		root: Type.Optional(Type.String({ description: "project 动作的根目录；省略=当前 buffer 所在项目（或 nvim cwd）" })),
		full: Type.Optional(Type.Boolean({ description: "project 动作：完整采集（多跑 git grep TODO）" })),
	});

	pi.registerTool({
		name: "nvim",
		label: "Neovim Context",
		description:
			"Read context from the user's live Neovim instance: current cursor/visual selection, buffer contents (including unsaved changes), LSP diagnostics, quickfix list, and a compact project overview (size/dirs/hot files/build). Prefer this over read/bash when the user refers to what they are looking at in their editor, and over find/grep for repo-level orientation.",
		promptSnippet: "Read the live Neovim editor state (unsaved buffers, cursor, visual selection, diagnostics, quickfix)",
		promptGuidelines: [
			"Call nvim with action=state first when the user says things like \"this function\", \"my selection\", \"what I'm looking at\" — it reveals the file, cursor line, and visual selection.",
			"Call nvim with action=project BEFORE any find/glob/grep sweep when asked about a repo's structure, size, entry points, where a feature lives, or how a project is organized — it returns a ~400 token overview (dirs/sizes/hot files/build) that replaces most exploration rounds.",
		],
		parameters: params,
		async execute(_toolCallId, p) {
			if (p.action === "list") {
				const list = await instances();
				return {
					content: [
						{
							type: "text",
							text:
								list.length === 0
									? `没有发现活着的 nvim（${REG_DIR}）`
									: list.map((i) => `${pinned?.pid === i.pid ? "* " : "- "}${label(i)}`).join("\n"),
						},
					],
					details: { instances: list, pinned: pinned?.pid },
				};
			}

			const { instance, error } = await needInstance();
			if (!instance) {
				return { content: [{ type: "text", text: error! }], details: { error: error! }, isError: true };
			}

			const req: Record<string, unknown> = { action: p.action };
			if (p.path) req.path = p.path;
			if (p.from) req.from = p.from;
			if (p.to) req.to = p.to;
			if (p.root) req.root = p.root;
			if (p.full) req.full = p.full;

			let res: any;
			try {
				// project 动作首次可能真跑 tokei（大仓库几秒），给它更长的窗口
				res = await rpc(instance.sock, req, p.action === "project" ? 60000 : 8000);
			} catch (e) {
				const msg = e instanceof Error ? e.message : String(e);
				if (pinned?.pid === instance.pid) pinned = undefined;
				return {
					content: [
						{
							type: "text",
							text: `nvim RPC 失败（${instance.sock}）：${msg}\n该实例可能已退出，或 nvim 侧没有加载 lua/lua/ask_agent/bridge.lua。`,
						},
					],
					details: { error: msg },
					isError: true,
				};
			}

			if (res?.ok === false) {
				return { content: [{ type: "text", text: `nvim: ${res.error}` }], details: res, isError: true };
			}

			let text: string;
			if (p.action === "project") {
				text = [
					`# 项目概览（来源 nvim · ${res.root} · ~${res.tokens} token · ${res.origin === "fresh" ? "刚采集" : "复用缓存"}）`,
					"",
					res.digest,
					"",
					"（这是索引，不是源码。结构/规模/归属类问题可以据此直接回答；需要细节时用 read 定点读，带行范围；不要用 find/grep 全库探查。）",
				].join("\n");
			} else if (p.action === "buffer") {
				const head = `${res.path}${res.modified ? " [未保存修改]" : ""} 行 ${res.from}-${res.to}/${res.total_lines ?? "?"}${
					res.truncated ? " (已截断)" : ""
				}`;
				text = `${head}\n${formatLines(res.lines ?? [], res.from ?? 1)}`;
			} else if (p.action === "state") {
				const bits: string[] = [];
				if (res.cwd && path.resolve(res.cwd) !== path.resolve(process.cwd())) {
					bits.push(
						`⚠️ nvim 当前项目 ${res.cwd} ≠ pi cwd ${process.cwd()} — 改文件请用绝对路径（或先向用户确认是哪个项目）`,
					);
				}
				bits.push(`cwd: ${res.cwd}`);
				bits.push(`file: ${res.path ?? "<none>"}${res.modified ? " [未保存]" : ""}`);
				bits.push(`cursor: ${res.cursor?.line}:${res.cursor?.col}  mode: ${res.mode}`);
				if (res.visual) {
					bits.push(`visual (${res.visual.kind}): ${res.visual.start_line}-${res.visual.end_line}`);
					bits.push(formatLines(res.visual.lines ?? [], res.visual.start_line));
				}
				bits.push(`diagnostics: ${res.diagnostic_count}`);
				if (res.quickfix?.size) bits.push(`quickfix: ${res.quickfix.size} 项${res.quickfix.title ? ` (${res.quickfix.title})` : ""}`);
				if (res.buffers?.length) {
					bits.push(`最近 buffer: ${res.buffers.map((b: any) => b.path).join(", ")}`);
				}
				if (res.tabs?.length > 1) {
					bits.push(
						"打开的 tab: " +
							res.tabs
								.map((t: any) => `${t.index}${t.active ? "*" : ""} ${t.cwd ?? "?"}${t.file ? ` (${t.file})` : ""}`)
								.join(" | "),
					);
				}
				text = bits.join("\n");
			} else if (p.action === "diagnostics") {
				if (res.clean) text = "没有诊断信息。";
				else
					text = res.files
						.map(
							(f: any) =>
								`${f.path}\n` +
								f.items
									.map((d: any) => `  ${d.line}:${d.col} ${d.severity} ${d.message}${d.source ? ` (${d.source})` : ""}`)
									.join("\n"),
						)
						.join("\n");
			} else {
				text = res.size
					? `${res.title || "quickfix"} (${res.size})\n` +
						res.items.map((i: any) => `${i.path ?? "<no file>"}:${i.line}:${i.col} ${i.text}`).join("\n")
					: "quickfix 为空。";
			}

			return { content: [{ type: "text", text }], details: { ...res, sock: instance.sock, pid: instance.pid } };
		},
	});

	// ---- 权限闸门：destructive 命令默认问人，不走卡片就退回 pi 自己的确认 ----
	// `ASK_AGENT_PERM=off` 关掉。没有 nvim 实例又不是 TUI（rpc/print 模式）时放行：
	// 那张卡片根本没人看，问下去只会把无人值守的跑批卡死。
	const DANGEROUS: RegExp[] = [
		/\brm\s+(-[A-Za-z]*[rf][A-Za-z]*\s+)+/,
		/\bgit\s+(push\s+(--force|-f)\b|reset\s+--hard\b|clean\s+-[A-Za-z]*f)/,
		/\b(mkfs|dd)\s/,
		/\bchmod\s+(-R\s+)?777\b/,
		/\bchown\s+-R\b/,
		/\b(curl|wget)\b[^|]*\|\s*(ba|z|da)?sh\b/,
		/\bsudo\b/,
		/\b(DROP|TRUNCATE)\s+(TABLE|DATABASE)\b/i,
		/\bnpm\s+publish\b/,
		/\b(shutdown|reboot|halt)\b/,
		/>\s*\/dev\/(sd|nvme|disk)/,
	];
	const PERM_TIMEOUT = 120_000;

	pi.on("tool_call", async (event, ctx) => {
		const perm = (process.env.ASK_AGENT_PERM ?? "nvim").toLowerCase();
		if (perm === "off" || perm === "0" || perm === "false") return;
		if (event.toolName !== "bash") return;
		const input = event.input as { command?: unknown } | undefined;
		const command = typeof input?.command === "string" ? input.command : "";
		if (!command || !DANGEROUS.some((re) => re.test(command))) return;

		const req: PromptRequest = {
			method: "confirm",
			title: "允许执行这条命令？",
			// 只给一眼能判断的部分：整条命令进卡片正文，太长的截断
			message: command.length > 1500 ? `${command.slice(0, 1500)}…` : command,
			timeout: PERM_TIMEOUT,
		};
		let allowed: boolean | undefined;
		const { instance } = await needInstance();
		if (instance) {
			try {
				const answer = await askNvim(instance, req, PERM_TIMEOUT);
				allowed = answer.cancelled ? false : answer.confirmed === true;
			} catch (e) {
				// 卡片没送达 vs 用户拒绝是两件事：前者继续找别的问法，后者必须拦住
				const msg = e instanceof Error ? e.message : String(e);
				if (msg === "cancelled") allowed = false;
				else console.error(`[nvim-context] permission card failed: ${msg}`);
			}
		}
		if (allowed === undefined) {
			if (ctx.mode === "tui") {
				try {
					allowed = (await ctx.ui.confirm("Allow this command?", command)) === true;
				} catch {
					// 连终端确认都弹不出来：fail open，别让确认机制本身成为故障点
					allowed = true;
				}
			} else {
				allowed = true;
			}
		}
		if (!allowed) {
			return {
				block: true,
				reason:
					"The user refused this command in their editor. Do not retry it as-is; ask what they want, or propose a safer alternative.",
			};
		}
	});

	const askParams = Type.Object({
		question: Type.String({ description: "要问用户的问题（一句话，显示为卡片标题）" }),
		message: Type.Optional(Type.String({ description: "补充说明，可多行（命令内容、涉及的文件等）" })),
		options: Type.Optional(
			Type.Array(Type.String(), {
				description: "候选答案；省略则让用户自由输入。给了选项时用户按 1-9 选，回车提交",
			}),
		),
		timeout_sec: Type.Optional(Type.Number({ description: "等多久（秒，默认 120）；超时就当用户没回答" })),
	});

	pi.registerTool({
		name: "nvim_ask",
		label: "Ask via Neovim",
		description:
			"Ask the user a question through a card in their running Neovim instance, and wait for the answer. Use it when a decision belongs to the human: a destructive command, which of two files they meant, an ambiguous requirement. Falls back to the terminal prompt when no Neovim instance is available.",
		promptSnippet: "Ask the human a question in their Neovim editor and block until they answer",
		promptGuidelines: [
			"Prefer nvim_ask over guessing whenever the next step is destructive or ambiguous; do not ask about things you can read from the repository yourself.",
			"Keep the question to one decision. Put the command or the alternatives in `message`, and the candidate answers in `options`.",
		],
		parameters: askParams,
		async execute(_toolCallId, p, signal, _onUpdate, ctx) {
			const options = (p.options ?? []).filter((o) => typeof o === "string" && o.trim() !== "");
			const timeoutMs = Math.max(5, Math.min(3600, p.timeout_sec ?? 120)) * 1000;
			const method: PromptRequest["method"] = options.length > 0 ? "select" : "input";
			const req: PromptRequest = {
				method,
				title: p.question,
				message: p.message,
				options: options.length > 0 ? options : undefined,
				timeout: timeoutMs,
			};

			const { instance } = await needInstance();
			let answer: PromptAnswer | undefined;
			let via = "nvim";
			if (instance) {
				try {
					answer = await askNvim(instance, req, timeoutMs, signal);
				} catch (e) {
					// 卡片没能送达（nvim 退出、socket 失效）才降级；用户主动取消不再打扰
					const msg = e instanceof Error ? e.message : String(e);
					if (msg === "cancelled") {
						return { content: [{ type: "text", text: "用户取消了这次提问。" }], details: { cancelled: true } };
					}
					via = `fallback (${msg})`;
				}
			} else {
				via = "terminal";
			}

			if (!answer) {
				// 没有 nvim / 卡片失败：退回 pi 自己的终端提示（非交互模式下这个也会失败）
				try {
					if (options.length > 0) {
						const picked = await ctx.ui.select(p.question, options);
						answer = { value: picked };
					} else {
						const typed = await ctx.ui.input(p.question, p.message);
						answer = { value: typed ?? undefined };
					}
				} catch {
					answer = undefined;
				}
			}

			if (!answer || answer.cancelled) {
				return {
					content: [{ type: "text", text: `用户没有回答（${via}）。` }],
					details: { answer: null, via },
					isError: true,
				};
			}
			const text = answer.confirmed !== undefined ? (answer.confirmed ? "允许" : "拒绝") : (answer.value ?? "");
			return {
				content: [{ type: "text", text: `用户回答：${text}` }],
				details: { answer, via },
			};
		},
	});

	pi.registerCommand("nvim-pin", {
		description: "绑定一个活着的 nvim 实例（不给参数时弹出选择列表）",
		handler: async (args, ctx) => {
			const query = (args ?? "").trim();
			const list = await instances();
			if (list.length === 0) {
				ctx.ui.notify(`没有发现活着的 nvim（${REG_DIR} 为空）`, "warning");
				return;
			}
			if (!query) {
				const picked = await pickInteractive(ctx);
				if (!picked) return;
				pinned = picked;
				ctx.ui.notify(`已绑定 ${label(picked)}`, "info");
				return;
			}
			const hit = list.find(
				(i) => String(i.pid) === query || i.cwd.includes(query) || (i.name ?? "").includes(query) || i.sock.includes(query),
			);
			if (!hit) {
				ctx.ui.notify(`没有匹配 "${query}" 的实例。候选：\n${list.map(label).join("\n")}`, "warning");
				return;
			}
			pinned = hit;
			ctx.ui.notify(`已绑定 ${label(hit)}`, "info");
		},
	});

	pi.registerCommand("nvim-status", {
		description: "查看当前绑定的 nvim 实例",
		handler: async (_args, ctx) => {
			const list = await instances();
			const head = pinned ? `已绑定: ${label(pinned)}` : "未绑定（只有一个候选时会自动绑定）";
			ctx.ui.notify([head, "", `可用实例 (${list.length}):`, ...list.map((i) => `- ${label(i)}`)].join("\n"), "info");
		},
	});
}
