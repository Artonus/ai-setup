### Task 3: `notes-hook`

**Files:** Create `tools/bin/notes-hook`, `tests/test_notes_hook.sh`.

**Interfaces:** Consumes `notes-index` and `notes-sync`. Produces:
- `notes-hook session-start`: runs `notes-sync --pull-only`, then `notes-index`; prints the index plus a six-line rules reminder (recall with `rg` before work, store decisions and root causes in `memory/`, work notes go under `work/`, never store secrets) and the content of `.sync-notice` if present. Silent exit 0 when the root does not exist.
- `notes-hook after-write --session ID --path P`: state file `${XDG_STATE_HOME:-~/.local/state}/notes-hook/<ID>.json` with counters `edited` (path outside the root) and `stored` (inside). Inside the root it runs `notes-index` and starts `notes-sync` in the background unless the last start was under 60 s ago.
- `notes-hook before-stop --session ID [--stop-hook-active]`: prints `{"decision":"block","reason":"Store what is worth keeping in memory/, or say there is nothing."}` once per session, only when `edited > 0`, `stored == 0`, not already nudged and not `--stop-hook-active`; otherwise prints nothing.
- `notes-hook claude <session-start|post-tool|stop>`: reads the Claude Code hook JSON on stdin (`session_id`, `tool_input.file_path`, `stop_hook_active`) and prints Claude's hook JSON (`hookSpecificOutput.additionalContext` for session start, `decision`/`reason` for stop). Bad stdin exits 0 silently.

- [ ] **Step 1: Write the failing tests** in `tests/test_notes_hook.sh` (fixture vault in `$T`, `XDG_STATE_HOME` in `$T`, `notes-sync` stubbed through `PATH`):
  - `test_notes_hook_session_start_prints_index_and_rules`.
  - `test_notes_hook_session_start_silent_when_root_missing`: exit 0, empty output.
  - `test_notes_hook_stop_nudges_once_when_files_edited_and_nothing_stored`: first call prints the block JSON, second prints nothing.
  - `test_notes_hook_stop_quiet_when_something_was_stored`.
  - `test_notes_hook_stop_respects_stop_hook_active`.
  - `test_notes_hook_after_write_reindexes_only_inside_root`.
  - `test_notes_hook_claude_session_start_emits_additional_context_json`: output parses with `jq` and has `.hookSpecificOutput.additionalContext`.
  - `test_notes_hook_fail_open_on_garbage_stdin`.
- [ ] **Step 2:** Run the suite. Expected: FAIL.
- [ ] **Step 3:** Implement `tools/bin/notes-hook` (python, executable) to the contract; call sibling scripts by path next to itself, not by `PATH`, except where the tests stub them.
- [ ] **Step 4:** Run `bash tests/run.sh`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(notes): add notes-hook`.

