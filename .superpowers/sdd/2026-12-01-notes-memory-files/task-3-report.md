# Task 3 report: notes-hook

Built tools/bin/notes-hook (python3, stdlib, 3.9-safe, executable) and tests/test_notes_hook.sh (14 tests, `test_notes_hook_` prefix).
Subcommands: session-start, after-write, before-stop, claude <session-start|post-tool|stop>. Fail-open: top-level catch-all, always exit 0.
Siblings found next to the real script path; NOTES_INDEX_BIN/NOTES_SYNC_BIN override. Pull-only sync and index run with 10 s timeouts; background sync via Popen(start_new_session, DEVNULL), throttled 60 s via state `last_sync`. State file atomic (mkstemp + os.replace), session id sanitized. Inside-root check uses realpath on both sides.

TDD: RED (before the script existed): `bash focus.sh <repo> notes_hook` -> "12 passed, 28 failed" (python: can't open notes-hook). GREEN: "40 passed, 0 failed". Full suite `bash tests/run.sh`: 1287 passed, 0 failed.

Files: tools/bin/notes-hook, tests/test_notes_hook.sh. tests/test_layout.sh untouched.

Concerns: none significant. Stop-nudge from `claude stop` uses default json.dumps spacing (valid JSON); direct before-stop output is compact exactly as in the brief.
