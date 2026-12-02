### Task 5: Claude Code wiring

**Files:** Modify `claude/settings.json`, `tests/test_layout.sh`, `tests/test_agent_guard_paths.sh` if the guard asks about the vault.

**Interfaces:** Consumes `~/bin/notes-hook` (linked by `install.sh` from `tools/bin`). Produces hooks: `SessionStart` (matcher `^(startup|resume|clear|compact|fork)$`) running `"$HOME/bin/notes-hook" claude session-start`; `PostToolUse` (matcher `Write|Edit|MultiEdit|NotebookEdit`) running `... claude post-tool`; `Stop` running `... claude stop`; `permissions.additionalDirectories` containing `~/Notes`.

- [ ] **Step 1: Write the failing tests:** `test_layout_settings_register_notes_hooks` (three hooks present with those commands), `test_layout_settings_allow_notes_directory`, and in the guard tests `test_agent_guard_paths_allow_vault_writes`: `agent-guard check-path write ~/Notes/memory/x.md` and `~/Notes/work/memory/x.md` give no `ask` or `deny`.
- [ ] **Step 2:** Run the suite. Expected: FAIL (at least the first two).
- [ ] **Step 3:** Edit `claude/settings.json`; keep the existing `PreToolUse` guard and the `SessionStart` herdr entry untouched. If the guard test fails, add the vault path to the allowed paths in `shared/agent-guard/policy.json`.
- [ ] **Step 4:** Run the suite, including `test_install` and `test_agent_guard_install` (the `--no-guard` copy must keep the new hooks). Expected: PASS.
- [ ] **Step 5: Commit** `feat(claude): register notes hooks`.

