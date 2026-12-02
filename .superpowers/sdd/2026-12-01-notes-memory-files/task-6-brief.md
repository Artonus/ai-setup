### Task 6: OpenCode V2 plugin

**Files:** Create `opencode/plugins/notes/index.js`, `tests/notes_plugin_opencode.test.mjs`, `tests/test_notes_opencode.sh`.

**Interfaces:** Consumes Task 0 findings and `notes-hook`. Produces a V2 plugin (shape as `opencode/plugins/agent-guard/index.js`) that: at session start injects the output of `notes-hook session-start` as instructions; after a write or edit tool finishes calls `notes-hook after-write --session ID --path P`; on idle calls `notes-hook before-stop` and, when it prints a block JSON and a follow-up message API exists, sends its `reason` once. The header comment lists every V2 API assumption.

- [ ] **Step 1: Write the failing test** `tests/notes_plugin_opencode.test.mjs`, modelled on `tests/agent_guard_opencode.test.mjs`, with a fake `notes-hook` (`NOTES_HOOK_BIN`): session start injects the fake output; a write event calls `after-write` with the path; a failing `notes-hook` never throws. Wrap it in `tests/test_notes_opencode.sh` like `test_agent_guard_opencode.sh`.
- [ ] **Step 2:** Run the suite. Expected: FAIL.
- [ ] **Step 3:** Implement the plugin; fail-open on every error, 2 s timeout per call (same as `agent-guard`).
- [ ] **Step 4:** Run the suite. Expected: PASS. Then on the work laptop, open a real OpenCode session and confirm the index appears in context and an edit under `~/Notes` updates `INDEX.md`.
- [ ] **Step 5: Commit** `feat(opencode): add notes plugin`.

