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

const BLOCK = JSON.stringify({ decision: "block", reason: "store something" });
function reset() {
  rmSync(argsFile, { force: true });
  for (const k of ["STUB_SLEEP", "STUB_EXIT", "STUB_START", "STUB_STOP"]) delete process.env[k];
}
const calls = () => (existsSync(argsFile) ? readFileSync(argsFile, "utf8").split("\n").filter(Boolean) : []);

// Fake V2 ctx. emitIdle(sessionID) pushes a session.idle event into the subscription.
async function load({ synthetic = true, put = true } = {}) {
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
      instructions: put ? { entry: { put: async (o) => { puts.push(o); } } } : {},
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
  await h.hooks.prompt({ sessionID: "s1" });
  await h.hooks.prompt({ sessionID: "s1" });
  await h.hooks.prompt({ sessionID: "s2" });
  assert.deepEqual(h.puts.map((p) => [p.sessionID, p.key, p.value]), [
    ["s1", "notes-index", "INDEX TEXT"],
    ["s2", "notes-index", "INDEX TEXT"],
  ]);
  assert.equal(calls().filter((c) => c === "session-start").length, 2);
  h.cleanup();
});

test("session start with empty output injects nothing", async () => {
  reset();
  const h = await load();
  await h.hooks.prompt({ sessionID: "s1" });
  assert.equal(h.puts.length, 0);
  h.cleanup();
});

test("session start without instructions.entry.put skips silently", async () => {
  reset(); process.env.STUB_START = "X";
  const h = await load({ put: false });
  await h.hooks.prompt({ sessionID: "s1" });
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
  await h.hooks.prompt({ sessionID: "s1" });
  await h.hooks["execute.after"](writeEvt());
  await h.emitIdle("s1");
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
    await h.hooks.prompt({ sessionID: "s1" });
    await h.hooks["execute.after"](writeEvt());
    await h.emitIdle("s1");
    h.cleanup();
  } finally {
    process.env.NOTES_HOOK_BIN = saved;
  }
});

test("a slow notes-hook is cut off and never throws", async () => {
  reset(); process.env.STUB_SLEEP = "5"; process.env.STUB_START = "late";
  const h = await load();
  const t0 = Date.now();
  await h.hooks.prompt({ sessionID: "s1" });
  assert.ok(Date.now() - t0 < 4000, "returns after the 2 s timeout");
  assert.equal(h.puts.length, 0);
  h.cleanup();
});

test("idle with block output sends one synthetic message, the second idle none", async () => {
  reset(); process.env.STUB_STOP = BLOCK;
  const h = await load();
  await h.emitIdle("s1");
  await h.emitIdle("s1");
  assert.deepEqual(h.sent, [{ sessionID: "s1", text: "store something" }]);
  assert.ok(calls().includes("before-stop --session s1"));
  h.cleanup();
});

test("idle without block output or without ctx.session.synthetic sends nothing", async () => {
  reset();
  let h = await load();
  await h.emitIdle("s1");
  assert.equal(h.sent.length, 0);
  h.cleanup();
  process.env.STUB_STOP = BLOCK;
  h = await load({ synthetic: false });
  await h.emitIdle("s1");
  assert.equal(h.sent.length, 0);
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
