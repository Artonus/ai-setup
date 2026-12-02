### Task 2: `notes-sync`

**Files:** Create `tools/bin/notes-sync`, `tests/test_notes_sync.sh`.

**Interfaces:** Produces `notes-sync [--root DIR] [--pull-only]`. Exit codes: 0 done or nothing to do; 1 secret found (nothing committed, index unstaged, output names file and line, never the value); 2 conflict (rebase aborted, files untouched, `<root>/.sync-notice` written); 3 unsafe setup (`work/` not ignored). Behaviour in order: refuse if unsafe; lock directory `<root>/.git/notes-sync.lock`, stale after 300 s; `git pull --rebase --autostash` (SSH `ConnectTimeout=5`, `BatchMode=yes`); stop here for `--pull-only`; `git add -A`; secret scan on the staged diff (private key headers, `AKIA[0-9A-Z]{16}`, `ghp_`/`sk-` followed by 20+ characters, and `password|secret|token|api_key` followed by `:` or `=` and 8+ non-space characters); `git commit -m sync` if staged changes exist; `git push` (skip silently when no remote).

- [ ] **Step 1: Write the failing tests** in `tests/test_notes_sync.sh` using a bare remote and two clones under `$T`:
  - `test_notes_sync_commits_and_pushes_changes`: remote log shows one `sync` commit.
  - `test_notes_sync_noop_when_clean`: no new commit.
  - `test_notes_sync_blocks_secret_without_leaking_value`: a file with `token = abcdefgh12345678` gives exit 1, no commit, output has the file name and not the value.
  - `test_notes_sync_conflict_aborts_cleanly`: both clones edit the same line, second run exits 2, `.sync-notice` exists, `git status` shows no rebase in progress, the local edit is intact.
  - `test_notes_sync_refuses_when_work_not_ignored`: exit 3, nothing committed.
  - `test_notes_sync_never_publishes_work_directory`: `work/x.md` with the ignore rule stays out of the remote.
  - `test_notes_sync_handles_spaces_and_polish_names`.
  - `test_notes_sync_pull_only_leaves_local_changes_uncommitted`.
  - `test_notes_sync_without_remote_commits_locally`: exit 0.
  - `test_notes_sync_stale_lock_is_ignored_fresh_lock_skips`: a fresh lock makes the run exit 0 without work.
- [ ] **Step 2:** Run the suite. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement `tools/bin/notes-sync` (bash, `set -u`) to the contract.
- [ ] **Step 4:** Run `bash tests/run.sh`. Expected: new tests pass, `shellcheck tools/bin/notes-sync` is clean if available.
- [ ] **Step 5: Commit** `feat(notes): add notes-sync`.

