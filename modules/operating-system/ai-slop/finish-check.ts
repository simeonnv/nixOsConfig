import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, statSync } from "node:fs";
import { delimiter, dirname, extname, join, relative } from "node:path";
import { stripVTControlCharacters } from "node:util";
import type {
	ExtensionAPI,
	ExtensionContext,
} from "@earendil-works/pi-coding-agent";

type Check = {
	name: string;
	run: string;
	fix?: string;
	needs?: string[];
	requires?: string[];
	split?: string;
	keep?: string;
};
type Language = {
	extensions: string[];
	root?: string | string[];
	checks: Check[];
};
type Config = {
	maxRounds: number;
	timeoutSeconds: number;
	maxOutputChars: number;
	fallbackPath: string;
	languageDb: string;
	exempt: string[];
	direnv: boolean;
	languages: Record<string, Language>;
};
type Declared = { runner: string; config: string };
type LanguageDb = Record<string, { type?: string; extensions?: string[] }>;
type Snapshot = Map<string, string>;
type Failure = {
	label: string;
	dir: string;
	check: Check;
	output: string;
	files: string[];
	omitted: number;
};
type Report = {
	failures: Failure[];
	problems: string[];
	unknown: string[];
	foreign: string[];
	sideEffects: string[];
};
type RunResult = {
	code: number;
	stdout: string;
	stderr: string;
	timedOut: boolean;
};
type Section = { name: string; head: string; body: string; failed: boolean };
type Level = "info" | "warning" | "error";

const KEY = "finish-check";
const DECLARED_CONFIGS = [".pre-commit-config.yaml", ".pre-commit-config.yml"];
const DECLARED_RUNNERS = ["pre-commit", "prek"];
const HOOK_RAN = /\.{3,}(Passed|Failed)\s*$/m;
const HOOK_HEADER = /^(.+?)\.{3,}.*?(Passed|Failed|Skipped)\s*$/;
const NOISE =
	/^\s*(Compiling|Checking|Downloading|Downloaded|Fresh|Blocking|Building|Updating|Locking|Adding|Installing|Finished)\s|^\s*cargo:(rerun-if-|rustc-|warning=\s*$)|^- duration: /;
const DEFAULTS: Config = {
	maxRounds: 2,
	timeoutSeconds: 300,
	maxOutputChars: 6000,
	fallbackPath: "",
	languageDb: "",
	exempt: [],
	direnv: true,
	languages: {},
};
const MAX_HASH_BYTES = 8 * 1024 * 1024;
const MAX_LISTED = 20;
const hashes = new Map<string, { stamp: string; hash: string }>();

function run(
	cmd: string,
	args: string[],
	cwd: string,
	timeoutMs: number,
	signal?: AbortSignal,
): Promise<RunResult> {
	return new Promise((done) => {
		execFile(
			cmd,
			args,
			{
				cwd,
				timeout: timeoutMs,
				signal,
				maxBuffer: 32 * 1024 * 1024,
				encoding: "utf8",
				env: {
					...process.env,
					NO_COLOR: "1",
					CLICOLOR: "0",
					CARGO_TERM_COLOR: "never",
					DIRENV_LOG_FORMAT: "",
				},
			},
			(error, stdout, stderr) => {
				const e = error as
					| (Error & { code?: unknown; killed?: boolean })
					| null;
				const code = !e ? 0 : typeof e.code === "number" ? e.code : 1;
				done({
					code,
					stdout: stdout ?? "",
					stderr: stderr ?? "",
					timedOut: Boolean(e?.killed),
				});
			},
		);
	});
}

function findDeclared(root: string): Declared | null {
	const config = DECLARED_CONFIGS.find((name) => existsSync(join(root, name)));
	if (!config) return null;
	for (const dir of (process.env.PATH ?? "").split(delimiter)) {
		const runner = DECLARED_RUNNERS.find(
			(name) => dir && existsSync(join(dir, name)),
		);
		if (runner) return { runner: join(dir, runner), config };
	}
	return { runner: "", config };
}

function programmingExtensions(db: LanguageDb): Map<string, string> {
	const byExt = new Map<
		string,
		{ name: string; type: string; primary: boolean }[]
	>();
	for (const [name, lang] of Object.entries(db)) {
		(lang.extensions ?? []).forEach((raw, index) => {
			const ext = raw.replace(/^\./, "").toLowerCase();
			const list = byExt.get(ext) ?? [];
			list.push({ name, type: lang.type ?? "", primary: index === 0 });
			byExt.set(ext, list);
		});
	}
	const result = new Map<string, string>();
	for (const [ext, claims] of byExt) {
		const primary = claims.filter((claim) => claim.primary);
		const pool = primary.length > 0 ? primary : claims;
		const first = pool[0];
		if (first && pool.every((claim) => claim.type === "programming"))
			result.set(ext, first.name);
	}
	return result;
}

function quote(value: string): string {
	return `'${value.replace(/'/g, `'\\''`)}'`;
}

function extOf(path: string): string {
	return extname(path).slice(1).toLowerCase();
}

function fingerprint(path: string): string {
	try {
		const stat = statSync(path);
		if (!stat.isFile()) return "dir";
		const stamp = `${stat.size}:${stat.mtimeMs}:${stat.ino}`;
		if (stat.size > MAX_HASH_BYTES) return stamp;
		const cached = hashes.get(path);
		if (cached?.stamp === stamp) return cached.hash;
		const hash = createHash("sha1").update(readFileSync(path)).digest("hex");
		hashes.set(path, { stamp, hash });
		return hash;
	} catch {
		hashes.delete(path);
		return "gone";
	}
}

async function gitRoot(cwd: string): Promise<string | null> {
	const res = await run(
		"git",
		["-C", cwd, "rev-parse", "--show-toplevel"],
		cwd,
		5000,
	);
	const root = res.stdout.trim();
	return res.code === 0 && root ? root : null;
}

async function snapshot(root: string): Promise<Snapshot | null> {
	const res = await run(
		"git",
		["-C", root, "status", "--porcelain=v1", "-z", "-uall"],
		root,
		15000,
	);
	if (res.code !== 0) return null;
	const snap: Snapshot = new Map();
	const parts = res.stdout.split("\0");
	for (let i = 0; i < parts.length; i++) {
		const entry = parts[i] ?? "";
		if (entry.length < 4) continue;
		if (entry[0] === "R" || entry[0] === "C") i++;
		const path = entry.slice(3);
		snap.set(path, fingerprint(join(root, path)));
	}
	return snap;
}

function diff(before: Snapshot, after: Snapshot): string[] {
	const changed: string[] = [];
	for (const path of new Set([...before.keys(), ...after.keys()])) {
		if (before.get(path) !== after.get(path)) changed.push(path);
	}
	return changed.sort();
}

function hasMarker(dir: string, marker: string): boolean {
	const split = marker.indexOf(":");
	const file = join(dir, split < 0 ? marker : marker.slice(0, split));
	if (!existsSync(file)) return false;
	if (split < 0) return true;
	try {
		return readFileSync(file, "utf8").includes(marker.slice(split + 1));
	} catch {
		return false;
	}
}

function markersOf(lang: Language | undefined): string[] {
	if (!lang?.root) return [];
	return typeof lang.root === "string" ? [lang.root] : lang.root;
}

function findUp(root: string, start: string, markers: string[]): string | null {
	let dir = start;
	while (dir.startsWith(root)) {
		if (markers.some((marker) => hasMarker(dir, marker))) return dir;
		if (dir === root) break;
		dir = dirname(dir);
	}
	return null;
}

function mentions(text: string, forms: string[]): boolean {
	for (const form of forms) {
		let at = text.indexOf(form);
		while (at >= 0) {
			const before = text[at - 1] ?? " ";
			const after = text[at + form.length] ?? " ";
			if (!/[\w.-]/.test(before) && !/\w/.test(after)) return true;
			at = text.indexOf(form, at + 1);
		}
	}
	return false;
}

function blocksOf(text: string, split?: string): string[] {
	const starts = split ? new RegExp(split) : null;
	const blocks: string[] = [];
	let current: string[] = [];
	for (const line of text.split("\n")) {
		const blank = !line.trim();
		if (blank || starts?.test(line)) {
			if (current.length > 0) blocks.push(current.join("\n"));
			current = [];
			if (blank) continue;
		}
		current.push(line);
	}
	if (current.length > 0) blocks.push(current.join("\n"));
	return blocks;
}

function focus(
	text: string,
	forms: string[],
	split?: string,
	keep?: string,
): { kept: string; omitted: number } {
	const always = keep ? new RegExp(keep, "m") : null;
	const blocks = blocksOf(text, split);
	const kept = blocks.filter(
		(block) => mentions(block, forms) || always?.test(block),
	);
	return { kept: kept.join("\n\n"), omitted: blocks.length - kept.length };
}

function sectionsOf(output: string): Section[] {
	const sections: Section[] = [];
	let current: Section | null = null;
	let inHead = false;
	for (const line of output.split("\n")) {
		const header = HOOK_HEADER.exec(line);
		if (header) {
			current = {
				name: (header[1] ?? "").trim(),
				head: line.trim(),
				body: "",
				failed: header[2] === "Failed",
			};
			sections.push(current);
			inHead = true;
			continue;
		}
		if (!current) continue;
		if (inHead && line.startsWith("- ")) {
			if (!line.startsWith("- duration:")) current.head += `\n${line}`;
			continue;
		}
		inHead = false;
		current.body += `${line}\n`;
	}
	return sections;
}

function denoise(text: string): string {
	return stripVTControlCharacters(text)
		.split("\n")
		.filter((line) => !NOISE.test(line))
		.join("\n")
		.replace(/\n{3,}/g, "\n\n")
		.trim();
}

function listed(paths: string[]): string {
	const shown = paths.slice(0, MAX_LISTED).join(", ");
	return paths.length > MAX_LISTED
		? `${shown} +${paths.length - MAX_LISTED} more`
		: shown;
}

export default function finishCheck(pi: ExtensionAPI): void {
	let config: Config = DEFAULTS;
	let extToLang = new Map<string, string>();
	let exempt = new Set<string>();
	let programming = new Map<string, string>();
	let root: string | null = null;
	let last: Snapshot | null = null;
	let rounds = 0;
	let present: string[] = [];
	let uncovered: string[] = [];
	let failing: string[] = [];
	let foreign: string[] = [];
	let declared: Declared | null = null;
	let configError: string | null = null;
	let direnv: boolean | undefined;
	const inflight = new Set<string>();
	const external = new Set<string>();
	const byChecks = new Set<string>();
	const runChanged = new Set<string>();
	const missingTools = new Map<string, string[]>();
	const touchedUnknown = new Set<string>();
	const told = new Set<string>();
	const notified = new Set<string>();

	function loadConfig(): void {
		const raw = (pi.getSettings() as unknown as Record<string, unknown>)[KEY];
		config = {
			...DEFAULTS,
			...(raw && typeof raw === "object" ? (raw as Partial<Config>) : {}),
		};
		configError = null;
		exempt = new Set(config.exempt.map((ext) => ext.toLowerCase()));
		programming = new Map();
		try {
			programming = programmingExtensions(
				JSON.parse(readFileSync(config.languageDb, "utf8")) as LanguageDb,
			);
		} catch (error) {
			configError = `cannot read languageDb: ${error instanceof Error ? error.message : String(error)}`;
		}
		extToLang = new Map();
		for (const [name, lang] of Object.entries(config.languages)) {
			for (const ext of lang.extensions) extToLang.set(ext.toLowerCase(), name);
		}
		const entries = (process.env.PATH ?? "").split(delimiter);
		const extra = config.fallbackPath
			.split(delimiter)
			.filter((entry) => entry && !entries.includes(entry));
		if (extra.length > 0)
			process.env.PATH = [...entries, ...extra].filter(Boolean).join(delimiter);
	}

	function notify(ctx: ExtensionContext, message: string, level: Level): void {
		if (ctx.hasUI) ctx.ui.notify(`finish-check: ${message}`, level);
		else console.error(`finish-check: ${message}`);
	}

	function needsChecker(ext: string): boolean {
		return programming.has(ext) && !exempt.has(ext);
	}

	function unknownExt(path: string): string | null {
		if (!root || declared) return null;
		const ext = extOf(path);
		if (!ext) return null;
		const lang = extToLang.get(ext);
		if (!lang) return needsChecker(ext) ? `.${ext}` : null;
		const markers = markersOf(config.languages[lang]);
		if (markers.length === 0) return null;
		return findUp(root, dirname(join(root, path)), markers) ? null : `.${ext}`;
	}

	async function census(): Promise<void> {
		present = [];
		uncovered = [];
		missingTools.clear();
		declared = null;
		if (!root) return;
		declared = findDeclared(root);
		if (declared) {
			present = ["pre-commit"];
			if (!declared.runner) missingTools.set("pre-commit", ["pre-commit"]);
			return;
		}
		const res = await run(
			"git",
			["-C", root, "ls-files", "-co", "--exclude-standard", "-z"],
			root,
			15000,
		);
		const counts = new Map<string, number>();
		const langs = new Set<string>();
		const located = new Map<string, boolean>();
		for (const path of res.stdout.split("\0")) {
			const ext = extOf(path);
			if (!ext) continue;
			const lang = extToLang.get(ext);
			if (lang) {
				const markers = markersOf(config.languages[lang]);
				const dir = dirname(join(root, path));
				const key = `${lang}\0${dir}`;
				let covered = located.get(key);
				if (covered === undefined) {
					covered = markers.length === 0 || findUp(root, dir, markers) !== null;
					located.set(key, covered);
				}
				if (covered) {
					langs.add(lang);
					continue;
				}
			} else if (!needsChecker(ext)) continue;
			counts.set(ext, (counts.get(ext) ?? 0) + 1);
		}
		present = [...langs].sort();
		uncovered = [...counts]
			.sort((a, b) => b[1] - a[1])
			.map(([ext, count]) => `.${ext}(${count})`);
		for (const lang of present) {
			const tools = new Set<string>();
			for (const check of config.languages[lang]?.checks ?? []) {
				const first = check.run.trim().split(/\s+/)[0] ?? "";
				for (const tool of check.needs ??
					(/^[\w.+-]+$/.test(first) ? [first] : []))
					tools.add(tool);
			}
			const probe = [...tools]
				.map(
					(tool) =>
						`command -v ${quote(tool)} >/dev/null || echo ${quote(tool)}`,
				)
				.join("; ");
			const found = await run("bash", ["-c", probe], root, 10000);
			const missing = found.stdout.split("\n").filter(Boolean);
			if (missing.length > 0) missingTools.set(lang, missing);
		}
	}

	function renderStatus(ctx: ExtensionContext): void {
		if (!ctx.hasUI) return;
		const theme = ctx.ui.theme;
		const bad = (text: string) => theme.fg("error", text);
		const parts: string[] = [];
		if (!root) {
			parts.push(bad("checks: OFF (not a git repo)"));
		} else if (present.length === 0) {
			parts.push(theme.fg("dim", "checks: none configured here"));
		} else {
			const langs = present.map((lang) => {
				const missing = missingTools.get(lang);
				return missing
					? bad(`${lang}(missing ${missing.join(",")})`)
					: theme.fg("success", lang);
			});
			const env = direnv ? theme.fg("dim", " (direnv)") : "";
			parts.push(`${theme.fg("dim", "checks:")} ${langs.join(" ")}${env}`);
		}
		if (configError) parts.push(bad("CONFIG ERROR"));
		if (failing.length > 0) parts.push(bad(`FAILING: ${failing.join(", ")}`));
		if (foreign.length > 0)
			parts.push(theme.fg("warning", `PRE-EXISTING: ${foreign.join(", ")}`));
		const none = [
			...uncovered,
			...[...touchedUnknown].filter(
				(item) => !uncovered.some((seen) => seen.startsWith(`${item}(`)),
			),
		];
		if (none.length > 0)
			parts.push(bad(`NO CHECKER: ${none.slice(0, 8).join(" ")}`));
		ctx.ui.setStatus(KEY, parts.join("  "));
	}

	function clip(text: string): string {
		const max = config.maxOutputChars;
		if (text.length <= max) return text;
		const head = text.slice(0, Math.floor(max * 0.6));
		const tail = text.slice(text.length - Math.floor(max * 0.4));
		const cut = text.slice(head.length, text.length - tail.length);
		return `${head}\n... ${cut.split("\n").length} lines truncated; rerun the check to see them ...\n${tail}`;
	}

	async function prepareEnv(ctx: ExtensionContext): Promise<void> {
		if (direnv !== undefined) return;
		direnv = false;
		if (!config.direnv || !root || !existsSync(join(root, ".envrc"))) return;
		if (ctx.hasUI) ctx.ui.setWorkingMessage("finish-check: loading direnv");
		const res = await run(
			"direnv",
			["exec", root, "true"],
			root,
			config.timeoutSeconds * 1000,
			ctx.signal,
		);
		if (res.code === 0) {
			direnv = true;
			return;
		}
		const reason =
			stripVTControlCharacters(`${res.stderr}\n${res.stdout}`)
				.trim()
				.split("\n")
				.pop() || `exit code ${res.code}`;
		notify(
			ctx,
			`direnv unavailable, checks run without the project environment: ${reason}`,
			"warning",
		);
	}

	function exec(
		ctx: ExtensionContext,
		cmd: string,
		args: string[],
		cwd: string,
	): Promise<RunResult> {
		const [file, argv] =
			direnv && root ? ["direnv", ["exec", root, cmd, ...args]] : [cmd, args];
		return run(file, argv, cwd, config.timeoutSeconds * 1000, ctx.signal);
	}

	function formsOf(dir: string, paths: string[]): string[] {
		const forms = new Set<string>();
		for (const path of paths) {
			const abs = join(root ?? "", path);
			forms.add(abs);
			forms.add(path);
			const local = relative(dir, abs);
			if (!local.startsWith("..")) forms.add(local);
		}
		return [...forms];
	}

	async function runDeclared(
		ctx: ExtensionContext,
		report: Report,
		source: Declared,
		dir: string,
	): Promise<void> {
		const groups = new Map<string, string[]>();
		for (const path of runChanged) {
			if (!existsSync(join(dir, path))) continue;
			const ext = extOf(path);
			groups.set(ext, [...(groups.get(ext) ?? []), path]);
		}
		const name = source.runner.split("/").pop() ?? "pre-commit";
		for (const [ext, files] of groups) {
			const label = ext ? `pre-commit (.${ext})` : "pre-commit";
			const args = [
				"run",
				"--color",
				"never",
				"-c",
				source.config,
				"--files",
				...files,
			];
			if (ctx.hasUI) ctx.ui.setWorkingMessage(`finish-check: ${label}`);
			let res = await exec(ctx, source.runner, args, dir);
			if (
				res.code !== 0 &&
				res.stdout.includes("files were modified by this hook")
			) {
				res = await exec(ctx, source.runner, args, dir);
			}
			if (ctx.signal?.aborted) return;
			const output = stripVTControlCharacters(`${res.stdout}\n${res.stderr}`);
			const ran = HOOK_RAN.test(output);
			if (res.timedOut) {
				report.problems.push(
					`${label}: timed out after ${config.timeoutSeconds}s`,
				);
				continue;
			}
			if (res.code === 0) {
				if (!ran && needsChecker(ext))
					report.unknown.push(`.${ext} (no pre-commit hook)`);
				continue;
			}
			if (!ran) {
				report.problems.push(
					`${label}: ${output.trim().split("\n")[0] ?? "failed"}`,
				);
				continue;
			}
			const forms = formsOf(dir, files);
			const parts: string[] = [];
			let omitted = 0;
			for (const section of sectionsOf(output)) {
				if (!section.failed) continue;
				const body = denoise(section.body);
				if (!body) {
					parts.push(section.head);
					continue;
				}
				const kept = focus(body, forms);
				if (!kept.kept) {
					report.foreign.push(`pre-commit/${section.name}`);
					continue;
				}
				omitted += kept.omitted;
				parts.push(`${section.head}\n\n${kept.kept}`);
			}
			if (parts.length === 0) continue;
			report.failures.push({
				label,
				dir,
				check: { name: "pre-commit", run: `${name} run --files <files>` },
				output: clip(parts.join("\n\n")),
				files,
				omitted,
			});
		}
	}

	async function runChecks(ctx: ExtensionContext): Promise<Report> {
		const report: Report = {
			failures: [],
			problems: [],
			unknown: [],
			foreign: [],
			sideEffects: [],
		};
		if (!root) return report;
		const top = root;
		await prepareEnv(ctx);
		if (declared?.runner) {
			await runDeclared(ctx, report, declared, root);
			report.foreign = [...new Set(report.foreign)];
			if (ctx.hasUI) ctx.ui.setWorkingMessage();
			const now = await snapshot(root);
			if (now && last) report.sideEffects = diff(last, now);
			if (now) last = now;
			return report;
		}
		const groups = new Map<
			string,
			{ lang: string; dir: string; changed: string[]; touched: string[] }
		>();
		for (const path of runChanged) {
			const ext = extOf(path);
			if (!ext) continue;
			const lang = extToLang.get(ext);
			if (!lang) {
				if (needsChecker(ext)) report.unknown.push(`.${ext}`);
				continue;
			}
			const markers = markersOf(config.languages[lang]);
			const dir =
				markers.length > 0
					? findUp(root, dirname(join(root, path)), markers)
					: root;
			if (!dir) {
				report.unknown.push(`.${ext}`);
				continue;
			}
			const key = `${lang}\0${dir}`;
			const group = groups.get(key) ?? {
				lang,
				dir,
				changed: [],
				touched: [],
			};
			const file = join(root, path);
			group.touched.push(path);
			if (existsSync(file)) group.changed.push(relative(dir, file));
			groups.set(key, group);
		}
		report.unknown = [...new Set(report.unknown)];

		const seen = new Set<string>();
		for (const { lang, dir, changed, touched } of groups.values()) {
			const def = config.languages[lang];
			if (!def) continue;
			const forms = formsOf(dir, touched);
			for (const check of def.checks) {
				const label = `${lang}/${check.name}`;
				const requires = check.requires ?? [];
				if (
					requires.length > 0 &&
					!changed.some((file) =>
						findUp(top, dirname(join(dir, file)), requires),
					)
				)
					continue;
				const scoped = /\{(files|changed)\}/.test(check.run);
				if (scoped && changed.length === 0) continue;
				const cmd = check.run.replace(
					/\{(files|changed)\}/g,
					changed.map(quote).join(" "),
				);
				if (ctx.hasUI) ctx.ui.setWorkingMessage(`finish-check: ${label}`);
				const res = await exec(ctx, "bash", ["-c", cmd], dir);
				if (ctx.signal?.aborted) return report;
				if (res.code === 0) continue;
				if (res.timedOut) {
					report.problems.push(
						`${label}: timed out after ${config.timeoutSeconds}s`,
					);
					continue;
				}
				if (res.code === 127) {
					report.problems.push(`${label}: tool not found`);
					continue;
				}
				let output = denoise(`${res.stdout}\n${res.stderr}`);
				let omitted = 0;
				if (!scoped && output) {
					const kept = focus(output, forms, check.split, check.keep);
					if (!kept.kept) {
						report.foreign.push(label);
						continue;
					}
					output = kept.kept;
					omitted = kept.omitted;
				}
				output = clip(output) || `exit code ${res.code}`;
				const id = `${label}\0${output}`;
				if (seen.has(id)) continue;
				seen.add(id);
				report.failures.push({
					label,
					dir,
					check,
					output,
					files: changed,
					omitted,
				});
			}
		}
		report.foreign = [...new Set(report.foreign)];
		if (ctx.hasUI) ctx.ui.setWorkingMessage();
		const now = await snapshot(root);
		if (now && last) report.sideEffects = diff(last, now);
		if (now) last = now;
		return report;
	}

	function formatReport(report: Report): string {
		const lines = [
			"[finish-check: automated, not the user]",
			"The project checks fail on the files you changed. Fix the findings below via bash, then give your final answer again.",
			"Running the listed fix commands on the listed files is pre-approved. Formatters rewrite files: re-read a file before editing it again.",
			"Only fix problems in the files you changed or problems your changes caused. Do not reformat or edit unrelated files, and do not silence findings by changing linter configuration or adding ignore annotations. If a finding cannot be fixed within that scope, leave it and say so in your final answer.",
		];
		for (const failure of report.failures) {
			const display = (cmd: string) =>
				cmd.replaceAll("{files}", "<files>").replaceAll("{changed}", "<files>");
			lines.push(
				"",
				`## ${failure.label} (cwd: ${relative(root ?? "", failure.dir) || "."})`,
			);
			lines.push(`check: ${display(failure.check.run)}`);
			if (failure.check.fix) lines.push(`fix: ${display(failure.check.fix)}`);
			if (failure.files.length > 0)
				lines.push(`<files>: ${listed(failure.files)}`);
			lines.push(failure.output);
			if (failure.omitted > 0)
				lines.push(
					`(${failure.omitted} more output block(s) about files you did not change were omitted)`,
				);
		}
		if (report.foreign.length > 0)
			lines.push(
				"",
				`Also failing, but only in files you did not change (pre-existing or environmental, leave them alone): ${report.foreign.join(", ")}`,
			);
		if (report.sideEffects.length > 0)
			lines.push(
				"",
				`[fs] changed by the checks: ${listed(report.sideEffects)}`,
			);
		if (report.unknown.length > 0) {
			lines.push(
				"",
				`No checker is configured for: ${report.unknown.join(", ")}. Say so in your final answer.`,
			);
		}
		return lines.join("\n");
	}

	pi.on("session_start", async (_event, ctx) => {
		loadConfig();
		inflight.clear();
		external.clear();
		byChecks.clear();
		runChanged.clear();
		touchedUnknown.clear();
		told.clear();
		hashes.clear();
		notified.clear();
		failing = [];
		foreign = [];
		rounds = 0;
		direnv = undefined;
		root = await gitRoot(ctx.cwd);
		last = root ? await snapshot(root) : null;
		await census();
		renderStatus(ctx);
		if (configError) notify(ctx, configError, "error");
		if (!root) notify(ctx, "not a git repo, checks are OFF", "error");
		if (uncovered.length > 0)
			notify(
				ctx,
				`no formatter/linter configured for ${uncovered.slice(0, 8).join(" ")}`,
				"error",
			);
		for (const [lang, tools] of missingTools)
			notify(ctx, `${lang} tools not found: ${tools.join(", ")}`, "error");
	});

	pi.on("before_agent_start", () => {
		rounds = 0;
		runChanged.clear();
		told.clear();
	});

	pi.on("tool_call", async (event) => {
		if (!root || event.toolName !== "bash") return;
		if (inflight.size === 0) {
			const now = await snapshot(root);
			if (now && last) for (const path of diff(last, now)) external.add(path);
			if (now) last = now;
		}
		inflight.add(event.toolCallId);
	});

	pi.on("tool_execution_end", (event) => {
		inflight.delete(event.toolCallId);
	});

	pi.on("tool_result", async (event) => {
		if (!root || event.toolName !== "bash") return;
		const now = await snapshot(root);
		if (!now) return;
		const changed = last ? diff(last, now) : [];
		last = now;
		for (const path of changed) runChanged.add(path);
		const notes: string[] = [];
		if (byChecks.size > 0) {
			notes.push(
				`[fs] changed by the finish checks: ${listed([...byChecks].sort())}`,
			);
			byChecks.clear();
		}
		if (external.size > 0) {
			notes.push(
				`[fs] changed outside your commands: ${listed([...external].sort())}`,
			);
			external.clear();
		}
		if (changed.length > 0) notes.push(`[fs] changed: ${listed(changed)}`);
		const unchecked = new Set<string>();
		for (const path of changed) {
			if (!existsSync(join(root, path))) continue;
			const ext = unknownExt(path);
			if (ext && !told.has(ext)) unchecked.add(ext);
		}
		if (unchecked.size > 0) {
			for (const ext of unchecked) {
				told.add(ext);
				touchedUnknown.add(ext);
			}
			notes.push(
				`[fs] no formatter/linter is configured for ${[...unchecked].join(", ")} here, so these changes are not checked automatically. Mention this in your final answer.`,
			);
		}
		if (notes.length === 0) return;
		const content = [...event.content];
		const tail = content[content.length - 1];
		if (tail?.type === "text")
			content[content.length - 1] = {
				...tail,
				text: `${tail.text}\n${notes.join("\n")}`,
			};
		else content.push({ type: "text", text: notes.join("\n") });
		return { content };
	});

	pi.on("agent_before_settle", async (event, ctx) => {
		if (!root || event.outcome !== "completed" || runChanged.size === 0) return;
		const report = await runChecks(ctx);
		if (ctx.signal?.aborted) return;
		failing = report.failures.map((failure) => failure.label);
		foreign = report.foreign;
		for (const item of report.unknown) touchedUnknown.add(item);
		renderStatus(ctx);
		for (const problem of report.problems) notify(ctx, problem, "error");
		const unnoticed = report.unknown.filter((item) => !notified.has(item));
		for (const item of unnoticed) notified.add(item);
		if (unnoticed.length > 0)
			notify(ctx, `NO CHECKER for ${unnoticed.join(", ")}`, "error");
		if (report.foreign.length > 0)
			notify(
				ctx,
				`failing outside the changed files (not sent to the agent): ${report.foreign.join(", ")}`,
				"warning",
			);
		const settling = report.failures.length === 0 || rounds >= config.maxRounds;
		if (settling && report.sideEffects.length > 0) {
			for (const path of report.sideEffects) byChecks.add(path);
			notify(
				ctx,
				`the checks rewrote ${listed(report.sideEffects)}`,
				"warning",
			);
		}
		const fresh = report.unknown.filter((item) => !told.has(item));
		for (const item of report.unknown) told.add(item);
		if (report.failures.length === 0) {
			if (fresh.length === 0 || rounds >= config.maxRounds) return;
			rounds++;
			return {
				entries: [
					...event.entries,
					{
						type: "custom_message",
						customType: KEY,
						content: `[finish-check: automated, not the user]\nNo checker is configured for: ${fresh.join(", ")}, so those changes were not checked. Nothing to fix; give your final answer again and mention this.`,
						display: true,
					},
				],
				continue: true,
			};
		}
		if (rounds >= config.maxRounds) {
			notify(
				ctx,
				`still failing after ${rounds} rounds: ${failing.join(", ")}`,
				"error",
			);
			return;
		}
		rounds++;
		return {
			entries: [
				...event.entries,
				{
					type: "custom_message",
					customType: KEY,
					content: formatReport(report),
					display: true,
				},
			],
			continue: true,
		};
	});
}
