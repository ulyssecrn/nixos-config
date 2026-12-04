// pi footer — port of claude-statusline.pl
// model | effort | wd branch | [████░░░░] ctx% | 5h:% 7d:% | resets:0h00m | $cost
//
// pi has no command-based status line, so this replaces the built-in footer
// through ctx.ui.setFooter. pi doesn't expose subscription limits to
// extensions, so they are read off the wire instead: Claude Pro/Max sends
// anthropic-ratelimit-unified-* headers on every response, and Sign in with
// ChatGPT sends a codex.rate_limits stream event (it talks WebSocket, so there
// may be no HTTP headers to read). Both segments stay hidden until the first
// response from that provider, and for everything without a subscription
// (genghis, OpenRouter).

import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { truncateToWidth } from "@earendil-works/pi-tui";

// base16 hex from home/palette.nix, substituted by pi.nix.
const base16: Record<string, string> = @base16@;
const fg = (hex: string) =>
	`\x1b[38;2;${[0, 2, 4].map((i) => parseInt(hex.slice(i, i + 2), 16)).join(";")}m`;
const BLUE = fg(base16.base0D);
const PURPLE = fg(base16.base0E);
const CYAN = fg(base16.base0C);
const GREEN = fg(base16.base0B);
const YELLOW = fg(base16.base0A);
const ORANGE = fg(base16.base09);
const RED = fg(base16.base08);
const WHITE = fg(base16.base05);
const R = "\x1b[0m";
const SEP = ` ${WHITE}|${R} `;

function heat(p: number, calm: string): string {
	if (p >= 90) return RED;
	if (p >= 75) return ORANGE;
	if (p >= 50) return YELLOW;
	return calm;
}

interface Window {
	label: string;
	pct: number;
	resetAt: number; // unix seconds, 0 if unknown
}

const num = (v: unknown): number | undefined => {
	const n = typeof v === "string" ? Number(v) : v;
	return typeof n === "number" && Number.isFinite(n) ? n : undefined;
};

// Codex reports its windows as primary/secondary, and which is which depends
// on the plan (Plus has only a weekly primary), so label by length.
function windowLabel(minutes: number): string {
	return minutes % 1440 === 0 ? `${minutes / 1440}d` : `${Math.round(minutes / 60)}h`;
}

export default function (pi: ExtensionAPI) {
	const limits = new Map<string, Window[]>();
	let requestRender = () => {};

	pi.on("after_provider_response", (event, ctx) => {
		const provider = ctx.model?.provider;
		if (!provider) return;
		const h = event.headers;
		const windows: Window[] = [];
		for (const [key, label] of [["5h", "5h"], ["7d", "7d"]] as const) {
			const util = num(h[`anthropic-ratelimit-unified-${key}-utilization`]);
			if (util === undefined) continue;
			windows.push({
				label,
				pct: util * 100,
				resetAt: num(h[`anthropic-ratelimit-unified-${key}-reset`]) ?? 0,
			});
		}
		for (const which of ["primary", "secondary"]) {
			const pct = num(h[`x-codex-${which}-used-percent`]);
			const minutes = num(h[`x-codex-${which}-window-minutes`]);
			if (pct === undefined || minutes === undefined) continue;
			windows.push({ label: windowLabel(minutes), pct, resetAt: num(h[`x-codex-${which}-reset-at`]) ?? 0 });
		}
		if (windows.length > 0) {
			limits.set(provider, windows);
			requestRender();
		}
	});

	pi.on("provider_stream_event", (event) => {
		const data = event.data as { type?: string; rate_limits?: Record<string, any> } | undefined;
		if (data?.type !== "codex.rate_limits" || !data.rate_limits) return;
		const windows: Window[] = [];
		for (const which of ["primary", "secondary"]) {
			const w = data.rate_limits[which];
			const pct = num(w?.used_percent);
			const minutes = num(w?.window_minutes);
			if (pct === undefined || minutes === undefined) continue;
			windows.push({ label: windowLabel(minutes), pct, resetAt: num(w.reset_at) ?? 0 });
		}
		if (windows.length > 0) {
			limits.set(event.provider, windows);
			requestRender();
		}
	});

	for (const e of ["thinking_level_select", "model_select"] as const) {
		pi.on(e, () => requestRender());
	}

	function line(ctx: ExtensionContext, branch: string | null): string {
		const model = ctx.model;
		let out = `${BLUE}${model?.name ?? model?.id ?? "?"}${R}`;

		const effort = pi.getThinkingLevel();
		if (model?.reasoning && effort !== "off") out += `${SEP}${PURPLE}${effort}${R}`;

		const home = process.env.HOME ?? "";
		const cwd = home && ctx.cwd.startsWith(home) ? `~${ctx.cwd.slice(home.length)}` : ctx.cwd;
		out += `${SEP}${CYAN}${cwd}${R}`;
		if (branch) out += ` ${ORANGE}${branch}${R}`;

		const pct = Math.min(100, Math.max(0, Math.round(ctx.getContextUsage()?.percent ?? 0)));
		const width = 20;
		const filled = Math.floor((pct * width) / 100);
		const col = heat(pct, GREEN);
		out += `${SEP}${WHITE}[${col}${"█".repeat(filled)}${"░".repeat(width - filled)}${WHITE}]${R} ${col}${String(pct).padStart(3)}%${R}`;

		const windows = model ? limits.get(model.provider) : undefined;
		if (windows?.length) {
			out += SEP + windows.map((w) => `${WHITE}${w.label}:${heat(w.pct, CYAN)}${Math.round(w.pct)}%${R}`).join(" ");
			const reset = windows.find((w) => w.resetAt > 0)?.resetAt ?? 0;
			if (reset > 0) {
				const left = Math.max(0, reset - Math.floor(Date.now() / 1000));
				const m = String(Math.floor((left % 3600) / 60)).padStart(2, "0");
				out += `${SEP}${WHITE}resets:${YELLOW}${Math.floor(left / 3600)}h${m}m${R}`;
			}
		}

		// Not in the Claude Code line: pi's built-in footer shows session cost,
		// which matters on OpenRouter. Hidden when zero (genghis, subscriptions).
		let cost = 0;
		for (const e of ctx.sessionManager.getBranch()) {
			if (e.type === "message" && e.message.role === "assistant") cost += e.message.usage?.cost?.total ?? 0;
		}
		if (cost > 0) out += `${SEP}${GREEN}$${cost.toFixed(2)}${R}`;

		return out;
	}

	pi.on("session_start", (_event, ctx) => {
		if (!ctx.hasUI) return;
		ctx.ui.setFooter((tui, _theme, footerData) => {
			requestRender = () => tui.requestRender();
			const unsub = footerData.onBranchChange(requestRender);
			return {
				dispose() {
					unsub();
					requestRender = () => {};
				},
				invalidate() {},
				render(width: number): string[] {
					const lines = [truncateToWidth(line(ctx, footerData.getGitBranch()), width)];
					// Keep other extensions' setStatus() texts (e.g. MCP) visible;
					// the built-in footer this replaces is where they'd show.
					const statuses = [...footerData.getExtensionStatuses().values()].filter(Boolean);
					if (statuses.length) lines.push(truncateToWidth(`${WHITE}${statuses.join("  ")}${R}`, width));
					return lines;
				},
			};
		});
	});
}
