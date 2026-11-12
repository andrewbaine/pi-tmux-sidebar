/**
 * pi-tmux-sidebar — Pi extension
 *
 * Publishes this Pi session's live status as tmux *pane user options* on the
 * pane Pi is running in ($TMUX_PANE). The tmux side (sidebar, popup switcher,
 * status-line summary) reads them with `tmux list-panes -a -F '#{@pi_state}'`.
 *
 * Options written (all strings):
 *   @pi_pid      pid of this pi process (used to detect crashed/stale panes)
 *   @pi_state    idle | working | waiting | done | error | aborted
 *   @pi_unread   "1" after a run settles, cleared by the tmux side on focus
 *   @pi_since    epoch seconds when @pi_state last changed
 *   @pi_tool     currently running tool, e.g. "bash: npm test"
 *   @pi_prompt   first line of the latest user prompt
 *   @pi_name     session display name (/name)
 *   @pi_model    provider/model id
 *   @pi_ctx      context usage percent (integer) or ""
 *   @pi_wait     title of the UI prompt pi is waiting on
 */

import { execFile } from "node:child_process";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

type Fields = Record<string, string>;

const ALL_KEYS = [
	"pid",
	"state",
	"unread",
	"since",
	"tool",
	"prompt",
	"name",
	"model",
	"ctx",
	"wait",
];

const now = () => String(Math.floor(Date.now() / 1000));

function oneLine(s: unknown, max = 120): string {
	const line = String(s ?? "")
		.replace(/\s+/g, " ")
		.trim();
	return line.length > max ? `${line.slice(0, max - 1)}…` : line;
}

function describeTool(name: string, args: any): string {
	const a = args ?? {};
	const detail = a.command ?? a.path ?? a.file_path ?? a.pattern ?? a.query ?? a.url ?? "";
	return oneLine(detail ? `${name}: ${detail}` : name, 80);
}

export default function (pi: ExtensionAPI) {
	const pane = process.env.TMUX_PANE;
	if (!pane || !process.env.TMUX) return; // not inside tmux: do nothing

	let enabled = false;
	let pending: Fields = {};
	let timer: NodeJS.Timeout | undefined;
	let chain: Promise<void> = Promise.resolve();
	const runningTools = new Map<string, string>();
	let lastRunErrored = false;
	let waiting = false;

	function tmux(args: string[]): Promise<void> {
		return new Promise((resolve) => {
			execFile("tmux", args, { timeout: 3000 }, () => resolve());
		});
	}

	function flush() {
		timer = undefined;
		const fields = pending;
		pending = {};
		const args: string[] = [];
		for (const [k, v] of Object.entries(fields)) {
			if (args.length) args.push(";");
			if (v === "") args.push("set-option", "-pqu", "-t", pane!, `@pi_${k}`);
			else args.push("set-option", "-pq", "-t", pane!, `@pi_${k}`, v);
		}
		if (args.length) chain = chain.then(() => tmux(args));
	}

	/** Queue option updates; state changes flush immediately, others are coalesced. */
	function set(fields: Fields, immediate = false) {
		if (!enabled) return;
		Object.assign(pending, fields);
		if (immediate) {
			if (timer) clearTimeout(timer);
			flush();
		} else if (!timer) {
			timer = setTimeout(flush, 150);
		}
	}

	function setState(state: string, extra: Fields = {}) {
		set({ state, since: now(), ...extra }, true);
	}

	function contextPercent(ctx: ExtensionContext): string {
		try {
			const p = ctx.getContextUsage()?.percent;
			return p == null ? "" : String(Math.round(p));
		} catch {
			return "";
		}
	}

	function modelName(ctx: ExtensionContext): string {
		const m = ctx.model;
		return m ? `${m.provider}/${m.id}` : "";
	}

	pi.on("session_start", async (_event, ctx) => {
		// Only the interactive TUI owns the pane; `pi -p` etc. should not clobber it.
		enabled = ctx.mode === "tui";
		if (!enabled) return;
		runningTools.clear();
		waiting = false;
		setState("idle", {
			pid: String(process.pid),
			unread: "",
			tool: "",
			wait: "",
			prompt: "",
			name: oneLine(pi.getSessionName() ?? "", 60),
			model: modelName(ctx),
			ctx: contextPercent(ctx),
		});
	});

	pi.on("session_info_changed", async (event) => {
		set({ name: oneLine(event.name ?? "", 60) });
	});

	pi.on("model_select", async (event) => {
		set({ model: `${event.model.provider}/${event.model.id}` });
	});

	pi.on("before_agent_start", async (event) => {
		if (event.messageType === "user" && event.prompt) set({ prompt: oneLine(event.prompt) });
	});

	pi.on("agent_start", async () => {
		lastRunErrored = false;
		setState("working", { unread: "", wait: "" });
	});

	pi.on("tool_execution_start", async (event) => {
		const desc = describeTool(event.toolName, event.args);
		runningTools.set(event.toolCallId, desc);
		set({ tool: desc });
	});

	pi.on("tool_execution_end", async (event) => {
		runningTools.delete(event.toolCallId);
		const remaining = [...runningTools.values()];
		set({ tool: remaining.length ? remaining[remaining.length - 1] : "" });
	});

	pi.on("ui_prompt_start", async (event) => {
		waiting = true;
		setState("waiting", { wait: oneLine(event.title ?? event.kind, 60) });
	});

	pi.on("ui_prompt_end", async (_event, ctx) => {
		waiting = false;
		setState(ctx.isIdle() ? "idle" : "working", { wait: "" });
	});

	pi.on("turn_end", async (_event, ctx) => {
		set({ ctx: contextPercent(ctx) });
	});

	pi.on("agent_end", async (event) => {
		const last = [...event.messages].reverse().find((m: any) => m.role === "assistant") as any;
		lastRunErrored = last?.stopReason === "error";
	});

	pi.on("agent_settled", async (event, ctx) => {
		runningTools.clear();
		if (waiting) return;
		const state = event.aborted ? "aborted" : lastRunErrored ? "error" : "done";
		setState(state, { unread: "1", tool: "", wait: "", ctx: contextPercent(ctx) });
	});

	pi.on("session_shutdown", async (event) => {
		if (!enabled) return;
		if (timer) clearTimeout(timer);
		pending = {};
		if (event.reason === "quit") {
			// Pi is exiting: remove every option so the pane drops out of the sidebar.
			const args: string[] = [];
			for (const k of ALL_KEYS) {
				if (args.length) args.push(";");
				args.push("set-option", "-pqu", "-t", pane, `@pi_${k}`);
			}
			await chain;
			await tmux(args);
		}
		enabled = false;
	});
}
