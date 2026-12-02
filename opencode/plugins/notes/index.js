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
// - UNVERIFIED: the prompt hook event carries sessionID, and awaiting the prompt hook blocks prompt admission
//   (so session-start, up to START_TIMEOUT_MS, delays the first prompt of a session, at most twice per session).
//
// Known trade-off: after-write and before-stop are cut off at 2 s (SIGTERM from spawnSync). On a large vault
// that can skip the state save or the INDEX.md refresh; INDEX.md is refreshed again by the next call.
// session-start runs asynchronously with a longer limit (notes-hook may pull for 10 s and index for 10 s).
import { spawn, spawnSync } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";

const TIMEOUT_MS = 2000;
const EDIT_TOOLS = new Set(["edit", "write", "patch"]);
const PATH_FIELDS = ["filePath", "path", "file_path"];
const START_TIMEOUT_MS = 20_000; // pull 10 s + index 10 s; override with NOTES_HOOK_START_TIMEOUT_MS (tests)
const MAX_START_ATTEMPTS = 2;
const MAX_SESSIONS = 500;

const started = new Set(); // sessions that already got session-start
const nudged = new Set(); // sessions that already got a follow-up message
const attempts = new Map(); // sessionID -> session-start attempts made (an attempt that injects text marks the session started)
const inflight = new Set(); // sessions with a session-start running

function remember(set, id) {
  set.add(id);
  while (set.size > MAX_SESSIONS) set.delete(set.values().next().value);
}

// Runs notes-hook; returns trimmed stdout, or "" on any failure (spawnSync blocks for up to 2 s).
function run(args) {
  try {
    const r = spawnSync(hookBin(), args, { encoding: "utf8", timeout: TIMEOUT_MS, maxBuffer: 1024 * 1024, stdio: ["ignore", "pipe", "ignore"] });
    if (r.error || r.status !== 0) return "";
    return typeof r.stdout === "string" ? r.stdout.trim() : "";
  } catch {
    return "";
  }
}

function hookBin() {
  return process.env.NOTES_HOOK_BIN || join(homedir(), "bin", "notes-hook");
}

// Async variant for session-start: does not freeze the TUI. Resolves with trimmed stdout, or "" on any failure or timeout.
function runAsync(args, timeoutMs) {
  return new Promise((resolve) => {
    let done = false;
    let out = "";
    let child = null;
    let timer = null;
    const finish = (value) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      resolve(value);
    };
    try {
      child = spawn(hookBin(), args, { stdio: ["ignore", "pipe", "ignore"], detached: true });
      child.stdout.setEncoding("utf8");
      child.stdout.on("data", (d) => { if (out.length < 1024 * 1024) out += d; });
      child.on("error", () => finish(""));
      child.on("close", (code) => finish(code === 0 ? out.trim() : ""));
      timer = setTimeout(() => {
        try { process.kill(-child.pid, "SIGKILL"); } catch { try { child.kill("SIGKILL"); } catch {} }
        finish("");
      }, timeoutMs);
    } catch {
      finish("");
    }
  });
}

function startTimeout() {
  const n = Number(process.env.NOTES_HOOK_START_TIMEOUT_MS);
  return Number.isFinite(n) && n > 0 ? n : START_TIMEOUT_MS;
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
    try {
      return await install(ctx);
    } catch {
      return () => {}; // never fail plugin load
    }
  },
};

async function install(ctx) {
  // V1 loaders pass a different context: do nothing there.
  if (typeof ctx?.tool?.hook !== "function") return;

  if (typeof ctx.session?.hook === "function") {
    await ctx.session.hook("prompt", async (e) => {
      try {
        const id = e?.sessionID;
        if (!id || started.has(id) || inflight.has(id) || (attempts.get(id) ?? 0) >= MAX_START_ATTEMPTS) return;
        const entry = ctx.session.instructions?.entry;
        if (typeof entry?.put !== "function") return;
        attempts.set(id, (attempts.get(id) ?? 0) + 1);
        inflight.add(id);
        let value = "";
        try {
          value = await runAsync(["session-start"], startTimeout());
        } finally {
          inflight.delete(id);
        }
        if (!value) return; // empty, failed or timed out: may retry on the next prompt, capped
        remember(started, id); // before put: a prompt arriving while put is awaited must not start again
        try {
          await entry.put({ sessionID: id, key: "notes-index", value });
        } catch {
          started.delete(id); // put failed: allow a retry (still capped by attempts)
        }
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
}
