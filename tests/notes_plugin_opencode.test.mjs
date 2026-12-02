// Tests for the OpenCode V2 notes plugin (node --test). notes-hook is replaced by a stub via NOTES_HOOK_BIN.
import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync, readFileSync, chmodSync, existsSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import plugin from "../opencode/plugins/notes/index.js";

const dir = mkdtempSync(join(tmpdir(), "notes-oc-"));
const stub = join(dir, "stub.sh");
const argsFile = join(dir, "args.log");
writeFileSync(
  stub,
  `#!/bin/sh
echo "$*" >> "$STUB_ARGS"
[ -n "$STUB_EXEC_SLEEP" ] && exec sleep "$STUB_EXEC_SLEEP"
if [ -n "$STUB_HANG" ]; then sleep "$STUB_HANG" & echo $! > "$STUB_PIDS"; echo $$ >> "$STUB_PIDS"; wait; fi
[ -n "$STUB_SLEEP" ] && sleep "$STUB_SLEEP"
case "$1" in
  session-start) [ -n "$STUB_START" ] && printf '%s' "$STUB_START" ;;
  before-stop) [ -n "$STUB_STOP" ] && printf '%s' "$STUB_STOP" ;;
esac
exit "\${STUB_EXIT:-0}"
`,
);
chmodSync(stub, 0o755);
process.env.NOTES_HOOK_BIN = stub;
process.env.STUB_ARGS = argsFile;
const pidsFile = join(dir, "pids.log");
process.env.STUB_PIDS = pidsFile;

const BLOCK = JSON.stringify({ decision: "block", reason: "store something" });
function reset() {
  rmSync(argsFile, { force: true });
  rmSync(pidsFile, { force: true });
  for (const k of ["STUB_SLEEP", "STUB_EXEC_SLEEP", "STUB_HANG", "STUB_EXIT", "STUB_START", "STUB_STOP"]) delete process.env[k];
}
// Plugin state is per sessionID and module-wide: every test uses its own ids so earlier tests cannot mask a case.
let seq = 0;
const sid = () => `s${++seq}`;
const calls = () => (existsSync(argsFile) ? readFileSync(argsFile, "utf8").split("\n").filter(Boolean) : []);

// Fake V2 ctx. emitIdle(sessionID) pushes a session.idle event into the subscription.
async function load({ synthetic = true, put = true, putDelay = 0 } = {}) {
  const hooks = {};
  const puts = [];
  const sent = [];
  const queue = [];
  let wake = null;
  let signal = null;
  const ctx = {
    tool: { hook: async (n, f) => { hooks[n] = f; } },
    session: {
      hook: async (n, f) => { hooks[n] = f; },
      instructions: put ? { entry: { put: async (o) => { if (putDelay) await new Promise((r) => setTimeout(r, putDelay)); puts.push(o); } } } : {},
      ...(synthetic ? { synthetic: async (o) => { sent.push(o); } } : {}),
    },
    event: {
      subscribe: (opts) => {
        signal = opts.signal;
        return {
          async *[Symbol.asyncIterator]() {
            while (!signal.aborted) {
              if (queue.length) { yield queue.shift(); continue; }
              await new Promise((r) => { wake = r; signal.addEventListener("abort", r, { once: true }); });
            }
          },
        };
      },
    },
  };
  const cleanup = await plugin.setup(ctx);
  const emitIdle = async (sessionID) => {
    queue.push({ type: "session.idle", properties: { sessionID }, sessionID });
    wake?.();
    await new Promise((r) => setTimeout(r, 100));
  };
  return { hooks, puts, sent, cleanup, emitIdle, signal: () => signal };
}
const writeEvt = (o) => ({ tool: "write", status: "completed", sessionID: "s1", input: { filePath: "/n/a.md" }, ...o });

test("setup is a no-op on a V1-style ctx", async () => {
  assert.equal(plugin.id, "notes");
  assert.equal(await plugin.setup({}), undefined);
  assert.equal(await plugin.setup({ tool: {} }), undefined);
});

test("session start injects the notes-hook output once per session", async () => {
  reset(); process.env.STUB_START = "INDEX TEXT";
  const h = await load();
  const [a, b] = [sid(), sid()];
  await h.hooks.prompt({ sessionID: a });
  await h.hooks.prompt({ sessionID: a });
  await h.hooks.prompt({ sessionID: b });
  assert.deepEqual(h.puts.map((p) => [p.sessionID, p.key, p.value]), [
    [a, "notes-index", "INDEX TEXT"],
    [b, "notes-index", "INDEX TEXT"],
  ]);
  assert.equal(calls().filter((c) => c === "session-start").length, 2);
  h.cleanup();
});

test("session start with empty output injects nothing", async () => {
  reset();
  const h = await load();
  const id = sid();
  for (let i = 0; i < 3; i++) await h.hooks.prompt({ sessionID: id });
  assert.equal(h.puts.length, 0);
  assert.equal(calls().filter((c) => c === "session-start").length, 2, "retried once, then capped at 2 attempts");
  h.cleanup();
});

test("a session whose first attempt was empty is injected on the retry", async () => {
  reset();
  const h = await load();
  const id = sid();
  await h.hooks.prompt({ sessionID: id });
  process.env.STUB_START = "LATE INDEX";
  await h.hooks.prompt({ sessionID: id });
  await h.hooks.prompt({ sessionID: id });
  assert.deepEqual(h.puts.map((p) => p.value), ["LATE INDEX"]);
  assert.equal(calls().filter((c) => c === "session-start").length, 2);
  h.cleanup();
});

test("session start without instructions.entry.put skips silently", async () => {
  reset(); process.env.STUB_START = "X";
  const h = await load({ put: false });
  await h.hooks.prompt({ sessionID: sid() });
  assert.equal(h.puts.length, 0);
  h.cleanup();
});

test("write, edit and patch events with a path call after-write", async () => {
  reset();
  const h = await load();
  for (const t of ["write", "edit", "patch"]) await h.hooks["execute.after"](writeEvt({ tool: t, input: { filePath: `/n/${t}.md` } }));
  await h.hooks["execute.after"](writeEvt({ input: { path: "/n/p.md" } }));
  await h.hooks["execute.after"](writeEvt({ input: { file_path: "/n/fp.md" } }));
  assert.deepEqual(calls(), [
    "after-write --session s1 --path /n/write.md",
    "after-write --session s1 --path /n/edit.md",
    "after-write --session s1 --path /n/patch.md",
    "after-write --session s1 --path /n/p.md",
    "after-write --session s1 --path /n/fp.md",
  ]);
  h.cleanup();
});

test("error status, non-edit tools and missing path do nothing", async () => {
  reset();
  const h = await load();
  await h.hooks["execute.after"](writeEvt({ status: "error" }));
  await h.hooks["execute.after"](writeEvt({ tool: "shell" }));
  await h.hooks["execute.after"](writeEvt({ tool: "read" }));
  await h.hooks["execute.after"](writeEvt({ input: {} }));
  await h.hooks["execute.after"](writeEvt({ input: undefined }));
  assert.deepEqual(calls(), []);
  h.cleanup();
});

test("a failing notes-hook never throws", async () => {
  reset(); process.env.STUB_EXIT = "3"; process.env.STUB_STOP = BLOCK;
  const h = await load();
  const id = sid();
  await h.hooks.prompt({ sessionID: id });
  await h.hooks["execute.after"](writeEvt());
  await h.emitIdle(id);
  assert.equal(calls().filter((c) => c === "session-start").length, 1, "the hook really ran");
  assert.equal(h.puts.length, 0);
  assert.equal(h.sent.length, 0);
  h.cleanup();
});

test("a missing notes-hook binary never throws", async () => {
  reset();
  const saved = process.env.NOTES_HOOK_BIN;
  process.env.NOTES_HOOK_BIN = join(dir, "does-not-exist");
  try {
    const h = await load();
    const id = sid();
    await h.hooks.prompt({ sessionID: id });
    await h.hooks["execute.after"](writeEvt());
    await h.emitIdle(id);
    h.cleanup();
  } finally {
    process.env.NOTES_HOOK_BIN = saved;
  }
});

test("a slow session-start (3 s, over the 2 s limit) is still injected", async () => {
  reset(); process.env.STUB_SLEEP = "3"; process.env.STUB_START = "SLOW INDEX";
  const h = await load();
  await h.hooks.prompt({ sessionID: sid() });
  assert.deepEqual(h.puts.map((p) => p.value), ["SLOW INDEX"]);
  h.cleanup();
});

const alive = (pid) => { try { process.kill(pid, 0); return true; } catch { return false; } };

test("a second prompt during a slow entry.put does not run session-start again", async () => {
  reset(); process.env.STUB_START = "ONCE";
  const h = await load({ putDelay: 400 });
  const id = sid();
  await Promise.all([h.hooks.prompt({ sessionID: id }), (async () => { await new Promise((r) => setTimeout(r, 200)); await h.hooks.prompt({ sessionID: id }); })()]);
  assert.equal(calls().filter((c) => c === "session-start").length, 1);
  assert.equal(h.puts.length, 1);
  h.cleanup();
});

test("a session-start that hangs is cut off by the start timeout without throwing", async () => {
  reset(); process.env.STUB_HANG = "30"; process.env.STUB_START = "never";
  process.env.NOTES_HOOK_START_TIMEOUT_MS = "500";
  try {
    const h = await load();
    const t0 = Date.now();
    await h.hooks.prompt({ sessionID: sid() });
    assert.ok(Date.now() - t0 < 5000, "returned after the start timeout");
    assert.equal(h.puts.length, 0);
    const pids = readFileSync(pidsFile, "utf8").split("\n").filter(Boolean).map(Number);
    assert.equal(pids.length, 2, "stub recorded its shell and its sleep");
    await new Promise((r) => setTimeout(r, 200));
    assert.deepEqual(pids.filter(alive), [], "the whole process group was killed");
    h.cleanup();
  } finally {
    delete process.env.NOTES_HOOK_START_TIMEOUT_MS;
  }
});

test("a slow after-write is cut off at 2 s without throwing", async () => {
  reset(); process.env.STUB_EXEC_SLEEP = "30";
  const h = await load();
  const t0 = Date.now();
  await h.hooks["execute.after"](writeEvt({ sessionID: sid() }));
  const took = Date.now() - t0;
  assert.ok(took >= 1500 && took < 5000, `cut off near 2 s (took ${took} ms)`);
  h.cleanup();
});

test("setup is wrapped: a throwing ctx yields a no-op cleanup", async () => {
  const cleanup = await plugin.setup({ tool: { hook: async () => { throw new Error("boom"); } } });
  assert.equal(typeof cleanup, "function");
  cleanup();
});

test("idle with block output sends one synthetic message, the second idle none", async () => {
  reset(); process.env.STUB_STOP = BLOCK;
  const h = await load();
  const id = sid();
  await h.emitIdle(id);
  await h.emitIdle(id);
  assert.deepEqual(h.sent, [{ sessionID: id, text: "store something" }]);
  assert.equal(calls().filter((c) => c === `before-stop --session ${id}`).length, 1);
  h.cleanup();
});

test("idle without block output sends nothing", async () => {
  reset();
  const h = await load();
  const id = sid();
  await h.emitIdle(id);
  assert.ok(calls().includes(`before-stop --session ${id}`), "before-stop was consulted");
  assert.equal(h.sent.length, 0);
  h.cleanup();
});

test("idle without ctx.session.synthetic does not even consult notes-hook", async () => {
  reset(); process.env.STUB_STOP = BLOCK;
  const h = await load({ synthetic: false });
  const id = sid();
  await h.emitIdle(id);
  assert.equal(h.sent.length, 0);
  assert.equal(calls().filter((c) => c.startsWith("before-stop")).length, 0, "before-stop not run, so the state flag is not burnt");
  h.cleanup();
});

test("cleanup aborts the subscription", async () => {
  reset();
  const h = await load();
  assert.equal(typeof h.cleanup, "function");
  assert.equal(h.signal().aborted, false);
  h.cleanup();
  assert.equal(h.signal().aborted, true);
});
