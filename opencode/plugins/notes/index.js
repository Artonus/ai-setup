// notes plugin for OpenCode V2. All logic lives in `notes-hook`; this plugin only
// forwards session events to it and injects or sends what it prints. Always fail-open.
//
// V2 API assumptions (Task 0, verified from the opencode v2.4.3 binary and docs unless marked):
// - export default { id, async setup(ctx) }; V1 loaders pass a ctx without ctx.tool.hook: do nothing there.
// - ctx.tool.hook("execute.after", cb): event { tool, input, status: "completed" | "error", sessionID, ... }.
//   Edit-type tools are named "edit", "write" and "patch".
// - UNVERIFIED: the path field inside event.input. filePath, path and file_path are tried in that order.
// - ctx.event.subscribe({ types: ["session.idle"], signal }) is an async iterable of events carrying the sessionID.
// - There is no session-start event. ctx.session.hook("prompt", cb) runs once per prompt admission, so the
//   first prompt per sessionID counts as session start. UNVERIFIED (experimental API):
//   ctx.session.instructions.entry.put({ sessionID, key, value }); skipped silently when missing.
// - UNVERIFIED: ctx.session.synthetic({ sessionID, text }) sends a follow-up message; skipped when missing.
import { spawnSync } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";

const TIMEOUT_MS = 2000;
const EDIT_TOOLS = new Set(["edit", "write", "patch"]);
const PATH_FIELDS = ["filePath", "path", "file_path"];
const MAX_SESSIONS = 500;

const started = new Set(); // sessions that already got session-start
const nudged = new Set(); // sessions that already got a follow-up message

function remember(set, id) {
  set.add(id);
  while (set.size > MAX_SESSIONS) set.delete(set.values().next().value);
}

// Runs notes-hook; returns trimmed stdout, or "" on any failure (spawnSync blocks for up to 2 s).
function run(args) {
  try {
    const bin = process.env.NOTES_HOOK_BIN || join(homedir(), "bin", "notes-hook");
    const r = spawnSync(bin, args, { encoding: "utf8", timeout: TIMEOUT_MS, maxBuffer: 1024 * 1024, stdio: ["ignore", "pipe", "ignore"] });
    if (r.error || r.status !== 0) return "";
    return typeof r.stdout === "string" ? r.stdout.trim() : "";
  } catch {
    return "";
  }
}

function pathOf(input) {
  if (!input || typeof input !== "object") return "";
  for (const f of PATH_FIELDS) if (typeof input[f] === "string" && input[f]) return input[f];
  return "";
}

function blockReason(out) {
  try {
    const o = JSON.parse(out);
    return o && o.decision === "block" && typeof o.reason === "string" && o.reason ? o.reason : "";
  } catch {
    return "";
  }
}

export default {
  id: "notes",
  async setup(ctx) {
    // V1 loaders pass a different context: do nothing there.
    if (typeof ctx?.tool?.hook !== "function") return;

    if (typeof ctx.session?.hook === "function") {
      await ctx.session.hook("prompt", async (e) => {
        try {
          const id = e?.sessionID;
          if (!id || started.has(id)) return;
          remember(started, id);
          const put = ctx.session.instructions?.entry?.put;
          if (typeof put !== "function") return;
          const value = run(["session-start"]);
          if (value) await put.call(ctx.session.instructions.entry, { sessionID: id, key: "notes-index", value });
        } catch {}
      });
    }

    await ctx.tool.hook("execute.after", async (e) => {
      try {
        if (!e || e.status !== "completed" || !EDIT_TOOLS.has(e.tool) || !e.sessionID) return;
        const path = pathOf(e.input);
        if (path) run(["after-write", "--session", String(e.sessionID), "--path", path]);
      } catch {}
    });

    const controller = new AbortController();
    const subscribe = ctx.event?.subscribe;
    if (typeof subscribe === "function") {
      (async () => {
        try {
          const events = subscribe.call(ctx.event, { types: ["session.idle"], signal: controller.signal });
          for await (const ev of events) {
            try {
              const id = ev?.sessionID ?? ev?.properties?.sessionID;
              if (!id || nudged.has(id) || typeof ctx.session?.synthetic !== "function") continue;
              const reason = blockReason(run(["before-stop", "--session", String(id)]));
              if (!reason) continue;
              remember(nudged, id);
              await ctx.session.synthetic({ sessionID: id, text: reason });
            } catch {}
          }
        } catch {}
      })();
    }
    return () => controller.abort();
  },
};
