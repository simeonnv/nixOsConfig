import { stripVTControlCharacters } from "node:util";
import type {
	CustomEntry,
	EntryRenderOptions,
	ExtensionAPI,
	ExtensionContext,
	Theme,
} from "@earendil-works/pi-coding-agent";
import { Box, type Component, Text, type TUI } from "@earendil-works/pi-tui";

type CoreEvent = {
	type?: unknown;
	job_id?: unknown;
	tool?: unknown;
	mode?: unknown;
	task?: unknown;
	model?: unknown;
	node?: unknown;
	duration_ms?: unknown;
	input?: unknown;
	reasoning?: unknown;
	output?: unknown;
	error?: unknown;
};

type InflightCall = {
	job_id: string;
	tool: string;
	mode: "sync" | "async";
	task: string;
	model?: string;
	call_args?: unknown;
	started_at: number;
};

type NetworkCallEntry = {
	job_id: string;
	tool: string;
	mode: "sync" | "async";
	model?: string;
	node?: string;
	duration_ms?: number;
	task: string;
	call_args?: unknown;
	request_input?: unknown;
	reasoning?: string;
	output: string;
	error: boolean;
};

type ParsedOutput = {
	meta: string[];
	body: string;
	reasoning?: string;
};

type AttachedRefSummary = {
	label: string;
	lines: number;
	chars: number;
	preview: string;
};

type TrackerState = {
	inflight: Map<string, InflightCall>;
	spin: number;
	timer: ReturnType<typeof setInterval> | null;
	tui: TUI | null;
	ctx: ExtensionContext | null;
	widget_mounted: boolean;
};

const ENTRY_TYPE = "vanadium-network-call";
const WIDGET_KEY = "vanadium-network";
const STATUS_KEY = "vanadium-network";
const SPINNER = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];
const PREVIEW_INPUT_LINES = 3;
const PREVIEW_OUTPUT_LINES = 8;
const PREVIEW_LINE_CHARS = 180;
const ASYNC_TTL_MS = 35 * 60 * 1000;
const REF_BLOCK_RE = /(?:^|\n)--- ([^\n]+?) ---\n/g;

function is_record(value: unknown): value is Record<string, unknown> {
	return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function clean_text(raw: string): string {
	return stripVTControlCharacters(raw).replace(/\r\n/g, "\n");
}

function format_duration(ms: number | undefined): string {
	if (typeof ms !== "number" || !Number.isFinite(ms) || ms < 0) return "";
	if (ms < 1000) return `${Math.round(ms)}ms`;
	if (ms < 60_000) return `${(ms / 1000).toFixed(1)}s`;
	const mins = Math.floor(ms / 60_000);
	const secs = Math.round((ms % 60_000) / 1000);
	return `${mins}m${secs}s`;
}

function expand_hint(options: EntryRenderOptions, label: string): string {
	const candidate = options as EntryRenderOptions & {
		keyHint?: (id: string, description: string) => string;
	};
	if (typeof candidate.keyHint === "function") {
		const rendered = candidate.keyHint("app.tools.expand", label);
		if (rendered) return rendered;
	}
	return label;
}

function clip_line(line: string, limit: number): string {
	return line.length > limit ? `${line.slice(0, limit - 1)}…` : line;
}

function extract_primary_input(
	task: string,
	call_args: unknown,
): {
	primary: string;
	extras: Record<string, unknown>;
} {
	if (!is_record(call_args)) {
		const fallback =
			task ||
			(call_args !== undefined ? JSON.stringify(call_args, null, 2) : "");
		return { primary: clean_text(fallback), extras: {} };
	}
	const extras: Record<string, unknown> = {};
	let primary = task;
	for (const [key, value] of Object.entries(call_args)) {
		if (key === "task" && typeof value === "string") {
			primary = value;
			continue;
		}
		if (key === "content" && typeof value === "string" && !primary) {
			primary = value;
			continue;
		}
		if (key === "mode" || key === "model" || value === undefined) continue;
		extras[key] = value;
	}
	if (!primary && Object.keys(extras).length > 0) {
		return { primary: clean_text(JSON.stringify(extras, null, 2)), extras: {} };
	}
	return { primary: clean_text(primary), extras };
}

function is_default_delegate_note(content: string): boolean {
	return (
		content.startsWith("You have no direct ") ||
		content.startsWith("This conversation has no direct ") ||
		content.startsWith("You are answering a delegated task")
	);
}

function extract_prior_messages(request_input: unknown): string[] {
	if (!is_record(request_input) || !is_record(request_input.body)) return [];
	const raw_messages = request_input.body.messages;
	if (!Array.isArray(raw_messages)) return [];
	const rendered: string[] = [];
	for (let i = 0; i < raw_messages.length; i++) {
		const msg = raw_messages[i];
		if (!is_record(msg)) continue;
		const role = typeof msg.role === "string" ? msg.role : "message";
		const content =
			typeof msg.content === "string"
				? clean_text(msg.content)
				: JSON.stringify(msg.content);
		if (i === 0 && role === "system" && is_default_delegate_note(content)) {
			continue;
		}
		if (i === raw_messages.length - 1 && role === "user") {
			continue;
		}
		rendered.push(`[${role}]\n${content}`);
	}
	return rendered;
}

function extract_attached_refs(
	request_input: unknown,
	primary: string,
): AttachedRefSummary[] {
	if (!is_record(request_input) || !is_record(request_input.body)) return [];
	const raw_messages = request_input.body.messages;
	if (!Array.isArray(raw_messages) || raw_messages.length === 0) return [];
	const last = raw_messages[raw_messages.length - 1];
	if (!is_record(last) || last.role !== "user" || typeof last.content !== "string") {
		return [];
	}
	const full = clean_text(last.content);
	const trimmed_primary = primary.trimEnd();
	const tail =
		trimmed_primary && full.startsWith(trimmed_primary)
			? full.slice(trimmed_primary.length).trim()
			: full;
	if (!tail.includes("--- ")) return [];
	const matches: { label: string; body_start: number; match_start: number }[] = [];
	REF_BLOCK_RE.lastIndex = 0;
	for (
		let match = REF_BLOCK_RE.exec(tail);
		match !== null;
		match = REF_BLOCK_RE.exec(tail)
	) {
		matches.push({
			label: match[1] ?? "Context",
			match_start: match.index,
			body_start: match.index + match[0].length,
		});
	}
	const summaries: AttachedRefSummary[] = [];
	for (let i = 0; i < matches.length; i++) {
		const current = matches[i];
		if (!current) continue;
		const next = matches[i + 1];
		const body = tail
			.slice(current.body_start, next ? next.match_start : tail.length)
			.trim();
		const first_nonempty =
			body
				.split("\n")
				.map((line) => line.trim())
				.find(Boolean) ?? "";
		summaries.push({
			label: current.label,
			lines: body ? body.split("\n").length : 0,
			chars: body.length,
			preview: first_nonempty,
		});
	}
	return summaries;
}

function parse_output(raw: string): ParsedOutput {
	const cleaned = clean_text(raw);
	if (!cleaned) return { meta: [], body: "(empty output)" };
	try {
		const parsed: unknown = JSON.parse(cleaned);
		if (is_record(parsed)) {
			const meta: string[] = [];
			if (typeof parsed.status === "string") meta.push(`status=${parsed.status}`);
			if (typeof parsed.thread_id === "string") {
				meta.push(`thread_id=${parsed.thread_id}`);
			}
			if (parsed.truncated === true) meta.push("truncated=true");
			if (typeof parsed.messages === "number") {
				meta.push(`messages=${parsed.messages}`);
			}
			const reasoning =
				typeof parsed.reasoning === "string" && parsed.reasoning
					? clean_text(parsed.reasoning)
					: undefined;
			if (typeof parsed.reply === "string") {
				return {
					meta,
					body: clean_text(parsed.reply) || "(empty reply)",
					reasoning,
				};
			}
			if (
				typeof parsed.error === "string" &&
				Object.keys(parsed).every((k) =>
					[
						"error",
						"status",
						"thread_id",
						"tool",
						"model",
						"messages",
						"reasoning",
					].includes(k),
				)
			) {
				return { meta, body: clean_text(parsed.error), reasoning };
			}
		}
		return { meta: [], body: JSON.stringify(parsed, null, 2) };
	} catch {
		return { meta: [], body: cleaned };
	}
}

function build_header(
	theme: Theme,
	badge: string,
	tool: string,
	meta_parts: string[],
	suffix: string,
): string {
	const name = theme.fg("toolTitle", theme.bold(`network_${tool}`));
	const meta =
		meta_parts.length > 0
			? ` ${theme.fg("muted", `· ${meta_parts.join(" · ")}`)}`
			: "";
	return `${badge} ${name}${meta}${suffix}`;
}

function render_entry(
	entry: CustomEntry<NetworkCallEntry>,
	options: EntryRenderOptions,
	theme: Theme,
): Component {
	const data = entry.data;
	if (!data) {
		return new Text(theme.fg("warning", "[vanadium-network] missing data"), 0, 0);
	}
	const box = new Box(1, 1, (text) =>
		theme.bg(data.error ? "toolErrorBg" : "toolSuccessBg", text),
	);
	const badge = data.error ? theme.fg("error", "✗") : theme.fg("success", "✓");
	const parsed_out = parse_output(data.output);
	const reasoning = data.reasoning
		? clean_text(data.reasoning)
		: parsed_out.reasoning;
	const meta_parts: string[] = [];
	if (data.model) meta_parts.push(theme.fg("accent", data.model));
	meta_parts.push(
		data.mode === "async" ? theme.fg("warning", "async") : "sync",
	);
	if (data.node) meta_parts.push(`node:${data.node}`);
	const duration = format_duration(data.duration_ms);
	if (duration) meta_parts.push(duration);
	if (reasoning) {
		const count = reasoning.split("\n").length;
		meta_parts.push(`thinking:${count}L`);
	}
	const hint = options.expanded
		? ` ${theme.fg("dim", `(${expand_hint(options, "to collapse")})`)}`
		: ` ${theme.fg("dim", `(${expand_hint(options, "for full call")})`)}`;

	const { primary, extras } = extract_primary_input(data.task, data.call_args);
	const attached_refs = extract_attached_refs(data.request_input, primary);
	if (attached_refs.length > 0) {
		meta_parts.push(`refs:${attached_refs.length}`);
	}
	const lines: string[] = [
		build_header(theme, badge, data.tool, meta_parts, hint),
	];

	if (!options.expanded) {
		const extra_keys = Object.entries(extras).map(
			([k, v]) =>
				`${k}=${typeof v === "string" ? clip_line(v, 48) : JSON.stringify(v)}`,
		);
		if (extra_keys.length > 0) {
			lines.push(
				theme.fg("dim", `▸ ${clip_line(extra_keys.join("  "), PREVIEW_LINE_CHARS)}`),
			);
		}
		if (primary) {
			const input_lines = primary.split("\n");
			for (const line of input_lines.slice(0, PREVIEW_INPUT_LINES)) {
				lines.push(theme.fg("muted", `▸ ${clip_line(line, PREVIEW_LINE_CHARS)}`));
			}
			if (input_lines.length > PREVIEW_INPUT_LINES) {
				lines.push(
					theme.fg(
						"dim",
						`  … +${input_lines.length - PREVIEW_INPUT_LINES} more input lines`,
					),
				);
			}
		}
		if (parsed_out.meta.length > 0) {
			lines.push(theme.fg("dim", parsed_out.meta.join(" · ")));
		}
		const out_color = data.error ? "error" : "toolOutput";
		const out_lines = parsed_out.body.split("\n");
		for (const line of out_lines.slice(0, PREVIEW_OUTPUT_LINES)) {
			lines.push(theme.fg(out_color, clip_line(line, PREVIEW_LINE_CHARS)));
		}
		if (out_lines.length > PREVIEW_OUTPUT_LINES) {
			lines.push(
				theme.fg(
					"muted",
					`… (${out_lines.length - PREVIEW_OUTPUT_LINES} more output lines)`,
				),
			);
		}
		box.addChild(new Text(lines.join("\n"), 0, 0));
		return box;
	}

	const meta_summary = [`job_id=${data.job_id}`, ...parsed_out.meta];
	lines.push(theme.fg("dim", meta_summary.join(" · ")));

	if (Object.keys(extras).length > 0) {
		lines.push("");
		lines.push(theme.fg("accent", theme.bold("── Parameters ──")));
		lines.push(theme.fg("muted", clean_text(JSON.stringify(extras, null, 2))));
	}

	const prior = extract_prior_messages(data.request_input);
	if (prior.length > 0) {
		lines.push("");
		lines.push(
			theme.fg(
				"accent",
				theme.bold(`── Thread Context (${prior.length} prior) ──`),
			),
		);
		lines.push(theme.fg("muted", prior.join("\n\n")));
	}

	if (primary) {
		lines.push("");
		lines.push(theme.fg("accent", theme.bold("── Input ──")));
		lines.push(theme.fg("text", primary));
	}

	if (attached_refs.length > 0) {
		lines.push("");
		lines.push(
			theme.fg(
				"accent",
				theme.bold(`── Attached Refs (${attached_refs.length}) ──`),
			),
		);
		for (const ref of attached_refs) {
			const head = `• ${ref.label} (${ref.lines}L, ${ref.chars} chars)`;
			const sample = ref.preview
				? ` — ${clip_line(ref.preview, 96)}`
				: "";
			lines.push(theme.fg("muted", `${head}${theme.fg("dim", sample)}`));
		}
	}

	if (reasoning) {
		lines.push("");
		lines.push(theme.fg("accent", theme.bold("── Specialist Thinking ──")));
		lines.push(theme.fg("thinkingText", reasoning));
	}

	lines.push("");
	lines.push(
		theme.fg(
			data.error ? "error" : "accent",
			theme.bold(data.error ? "── Error ──" : "── Output ──"),
		),
	);
	lines.push(theme.fg(data.error ? "error" : "toolOutput", parsed_out.body));

	box.addChild(new Text(lines.join("\n"), 0, 0));
	return box;
}

function render_widget_box(state: TrackerState, theme: Theme): Box {
	const box = new Box(1, 0, (text) => theme.bg("toolPendingBg", text));
	const expanded = state.ctx?.ui.getToolsExpanded() ?? false;
	const frame = SPINNER[state.spin % SPINNER.length] ?? "⠋";
	const now = Date.now();
	const blocks: string[] = [];

	for (const call of state.inflight.values()) {
		const meta_parts: string[] = [];
		if (call.model) meta_parts.push(theme.fg("accent", call.model));
		meta_parts.push(
			call.mode === "async" ? theme.fg("warning", "async") : "sync",
		);
		meta_parts.push(format_duration(now - call.started_at));
		const header = build_header(
			theme,
			theme.fg("accent", frame),
			call.tool,
			meta_parts,
			"",
		);
		const { primary, extras } = extract_primary_input(
			call.task,
			call.call_args,
		);
		const item_lines = [header];
		if (expanded) {
			if (Object.keys(extras).length > 0) {
				item_lines.push(
					theme.fg("muted", clean_text(JSON.stringify(extras, null, 2))),
				);
			}
			if (primary) item_lines.push(theme.fg("text", primary));
		} else if (primary) {
			const first = primary.split("\n")[0] ?? "";
			const more = primary.includes("\n") ? " …" : "";
			item_lines.push(
				theme.fg("muted", `  ${clip_line(first, PREVIEW_LINE_CHARS)}${more}`),
			);
		}
		blocks.push(item_lines.join("\n"));
	}

	box.addChild(new Text(blocks.join("\n"), 0, 0));
	return box;
}

class LiveNetworkWidget implements Component {
	private state: TrackerState;
	private theme: Theme;

	constructor(state: TrackerState, theme: Theme) {
		this.state = state;
		this.theme = theme;
	}

	invalidate(): void {}

	render(width: number): string[] {
		if (this.state.inflight.size === 0) return [];
		return render_widget_box(this.state, this.theme).render(width);
	}
}

function stop_timer(state: TrackerState): void {
	if (state.timer !== null) {
		clearInterval(state.timer);
		state.timer = null;
	}
}

function prune_stale_async(state: TrackerState): void {
	const cutoff = Date.now() - ASYNC_TTL_MS;
	for (const [job_id, call] of state.inflight.entries()) {
		if (call.started_at < cutoff) state.inflight.delete(job_id);
	}
}

function sync_live_ui(state: TrackerState, ctx: ExtensionContext): void {
	state.ctx = ctx;
	prune_stale_async(state);
	if (!ctx.hasUI) return;

	if (state.inflight.size === 0) {
		stop_timer(state);
		state.tui = null;
		state.widget_mounted = false;
		ctx.ui.setStatus(STATUS_KEY, undefined);
		ctx.ui.setWidget(WIDGET_KEY, undefined);
		return;
	}

	const names = [...state.inflight.values()].map(
		(call) => `network_${call.tool}${call.mode === "async" ? ":async" : ""}`,
	);
	ctx.ui.setStatus(STATUS_KEY, names.join(", "));

	if (ctx.mode === "tui") {
		if (!state.widget_mounted) {
			state.widget_mounted = true;
			ctx.ui.setWidget(WIDGET_KEY, (tui, theme) => {
				state.tui = tui;
				return new LiveNetworkWidget(state, theme);
			});
		}
		if (state.timer === null) {
			state.timer = setInterval(() => {
				if (state.inflight.size === 0) {
					stop_timer(state);
					return;
				}
				state.spin = (state.spin + 1) % SPINNER.length;
				state.tui?.requestRender();
			}, 120);
		}
		state.tui?.requestRender();
	}
}

function clear_all(state: TrackerState, ctx: ExtensionContext): void {
	state.inflight.clear();
	stop_timer(state);
	sync_live_ui(state, ctx);
}

function handle_core_event(
	pi: ExtensionAPI,
	state: TrackerState,
	ctx: ExtensionContext,
	core: CoreEvent,
): void {
	const job_id = typeof core.job_id === "string" ? core.job_id : "";
	if (!job_id) return;

	if (core.type === "call") {
		const tool = typeof core.tool === "string" && core.tool ? core.tool : "task";
		const mode = core.mode === "async" ? "async" : "sync";
		const task = typeof core.task === "string" ? core.task : "";
		const model =
			typeof core.model === "string" && core.model ? core.model : undefined;
		state.inflight.set(job_id, {
			job_id,
			tool,
			mode,
			task,
			model,
			call_args: core.input,
			started_at: Date.now(),
		});
		sync_live_ui(state, ctx);
		return;
	}

	if (core.type === "result") {
		const started = state.inflight.get(job_id);
		state.inflight.delete(job_id);
		sync_live_ui(state, ctx);

		const tool =
			(typeof core.tool === "string" && core.tool) || started?.tool || "task";
		const mode = started?.mode ?? "sync";
		const model =
			(typeof core.model === "string" && core.model) || started?.model;
		const node =
			typeof core.node === "string" && core.node ? core.node : undefined;
		const duration_ms =
			typeof core.duration_ms === "number"
				? core.duration_ms
				: started
					? Date.now() - started.started_at
					: undefined;
		const output =
			typeof core.output === "string"
				? core.output
				: core.output !== undefined
					? JSON.stringify(core.output, null, 2)
					: "";
		const parsed_out = parse_output(output);
		const reasoning =
			(typeof core.reasoning === "string" && core.reasoning) ||
			parsed_out.reasoning ||
			undefined;

		pi.appendEntry<NetworkCallEntry>(ENTRY_TYPE, {
			job_id,
			tool,
			mode,
			model,
			node,
			duration_ms,
			task: started?.task ?? "",
			call_args: started?.call_args,
			request_input: core.input,
			reasoning,
			output,
			error: Boolean(core.error),
		});
	}
}

export default function vanadium_network(pi: ExtensionAPI): void {
	const state: TrackerState = {
		inflight: new Map(),
		spin: 0,
		timer: null,
		tui: null,
		ctx: null,
		widget_mounted: false,
	};

	pi.registerEntryRenderer<NetworkCallEntry>(ENTRY_TYPE, render_entry);

	pi.on("session_start", (_event, ctx) => {
		clear_all(state, ctx);
	});

	pi.on("provider_stream_event", (event, ctx) => {
		if (!is_record(event.data)) return;
		const raw_core = event.data.core_event;
		if (!is_record(raw_core)) return;
		handle_core_event(pi, state, ctx, raw_core as CoreEvent);
	});

	pi.on("agent_end", (_event, ctx) => {
		for (const [job_id, call] of state.inflight.entries()) {
			if (call.mode === "sync") state.inflight.delete(job_id);
		}
		sync_live_ui(state, ctx);
	});

	pi.on("session_shutdown", (_event, ctx) => {
		clear_all(state, ctx);
	});
}
