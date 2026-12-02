### Task 9b: Meeting notes into the vault

**Files:** Modify `shared/agents/meeting-notes.md`, `tools/bin/meeting-notes-run`, `tools/bin/meeting-notify` and `tests/test_notes_run.sh` as needed; read the other `meeting-*` tools first to find every Trilium dependency.

**Interfaces:** Produces meeting notes as Markdown files at `$NOTES_DIR/work/Meetings/YYYY-MM-DD <title>.md` (my call: meetings are work, so they stay out of git; the user may redirect). Frontmatter: `description`, `tags`, `updated`, and `transcript: <filename>` which replaces the Trilium `#transcript` label for the "already processed" check. Open items from the previous meeting are read from the previous file of the same series. The agent's closing report line `NOTE_ID: <Trilium note id>` becomes `NOTE_PATH: <absolute path>`; the Todoist step is unchanged.

- [ ] **Step 1:** Update the tests in `tests/test_notes_run.sh` (and any test of the notifier) to expect `NOTE_PATH` and a file under `work/Meetings/`; add `test_notes_run_skips_transcript_already_in_vault`. Run the suite. Expected: FAIL.
- [ ] **Step 2:** Rewrite the agent and the runner for files; remove every Trilium mention from the meeting tools.
- [ ] **Step 3:** Run the suite. Expected: PASS. Run the runner once on a short test transcript and check the resulting file and its frontmatter.
- [ ] **Step 4: Commit** `feat(meeting): write meeting notes into the vault`.

