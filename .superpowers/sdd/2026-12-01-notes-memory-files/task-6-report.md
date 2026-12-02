# Task 6 report: OpenCode notes plugin

Status: DONE. Commit b52a457 `feat(opencode): add notes plugin` (no trailers).

Files: opencode/plugins/notes/index.js, tests/notes_plugin_opencode.test.mjs, tests/test_notes_opencode.sh.

TDD: RED = module not found (suite failed); then GREEN after the plugin (one test-harness typo fixed on the way).
Tests: new suite 12/12 pass; `bash tests/run.sh` 1361 passed, 32 failed (the 32 baseline agent-guard failures; none new).

## Behaviour
- session-start: `notes-hook session-start` takes no args and prints text. Run on first prompt per session (`ctx.session.hook("prompt")`), injected with `ctx.session.instructions.entry.put({sessionID, key:"notes-index", value})`. Skipped silently when put is missing or output is empty.
- after-write: `execute.after`, status completed, tool edit/write/patch, path from filePath/path/file_path, calls `after-write --session ID --path P`.
- idle: `session.idle` subscription (detached loop) calls `before-stop --session ID`; on `{decision:"block",reason}` sends `ctx.session.synthetic({sessionID,text:reason})` once per session. Setup returns a cleanup that aborts the controller.
- spawnSync, 2 s timeout, NOTES_HOOK_BIN else ~/bin/notes-hook, fail-open everywhere. API assumptions are in the header comment, unverified ones marked (input path field, instructions.entry.put, session.synthetic).

## Task 10 must add
- agent-guard is not listed in opencode/opencode.json "plugins" (that array only has superpowers). It is loaded because install.sh `link_children opencode plugins "$OPENCODE_DIR/plugins"` symlinks every dir under opencode/plugins into ~/.config/opencode/plugins, with the dir filtered by the `--guard` flag (install.sh ~148-151: `opencode/plugins) ... grep -vx 'agent-guard'`). So the notes plugin dir is picked up automatically on the next `install.sh` run; no opencode.json change needed.
- Task 10 must: confirm the install links opencode/plugins/notes (and that the filter at install.sh:148-151 does not drop it), ensure ~/bin/notes-hook is installed (tools/bin), and run install.sh. Not done here.

## Concerns
- `session-start` runs notes-sync --pull-only (up to 10 s) and notes-index (up to 10 s), but the plugin's 2 s timeout (per brief) may cut it off on a slow pull and inject nothing. Consider a longer timeout for session-start only.
- spawnSync blocks the event loop up to 2 s per call (same as agent-guard).
- Session-start injection via the prompt hook, the input path field and synthetic follow-up are unverified against a live OpenCode.
- Step 4 (real OpenCode session: index in context, edit under ~/Notes updates INDEX.md) is a user live check; I did not run `opencode`.

## Fix round 1
Commit: see `git log` (fix(opencode): make the notes plugin session-start robust).
- session-start now runs async (spawn, detached, process-group SIGKILL on timeout) with a 20 s limit (env NOTES_HOOK_START_TIMEOUT_MS overrides, for tests). after-write and before-stop stay spawnSync at 2 s. A session counts as started only after output was injected; empty/failed/timed-out results retry on a later prompt, capped at 2 attempts; concurrent prompts of one session are de-duplicated.
- Tests use a unique sessionID per test. New/changed tests: slow (3 s) session-start still injected; hanging hook cut off by the start timeout; slow after-write cut off near 2 s; retry cap (3 prompts -> 2 calls); retry succeeds after an empty first attempt; idle without synthetic must not even call before-stop; throwing ctx gives a no-op cleanup.
- Mutation proof (each RED, then restored): start timeout 2 s -> slow test fails; no attempt cap -> empty-output test fails; synthetic guard removed -> idle-without-synthetic fails; start timeout ignored -> hang test fails (20 s); after-write timeout removed -> slow after-write fails (30 s).
- Header documents: after-write/before-stop 2 s SIGTERM trade-off, and the two assumptions (prompt event carries sessionID; awaiting the prompt hook blocks admission, so first prompt can wait up to 20 s, at most twice per session).
- Setup body wrapped in try/catch returning a no-op cleanup.
- Results: plugin suite 17/17; tests/run.sh 1361 passed, 32 failed (baseline).

## Fix round 2
- 824e90b fix(opencode): mark the notes session started before entry.put: started is set before entry.put (rolled back if put throws); test with a slow put and two prompts (RED before the fix: session-start ran twice); attempts comment reworded; hang test now proves the process group (stub shell and its sleep) is dead; after-write stub uses `exec sleep` so no orphan remains. Plugin suite 18/18.
- Test env fix (commit "fix(tests): run the suite with a TMPDIR outside /tmp"): tests/lib.sh (the single shared entry; there is no tests/focus.sh) exports TMPDIR to a fresh dir under ${XDG_CACHE_HOME:-$HOME/.cache} when it is unset or under /tmp, removed by an EXIT trap. `bash tests/run.sh`: 1393 passed, 0 failed (was 1361/32). A single-file run (lib.sh + test_agent_guard_paths.sh sourced by hand, 124 passed) also works; the cache dir is cleaned up.
