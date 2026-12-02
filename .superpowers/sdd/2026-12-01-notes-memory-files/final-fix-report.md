# Final whole-branch review: fix report

Branch feat/notes-memory-files, base d585945. Commits:
- 7ba4862 fix(notes): close work/ and secret-scan gaps found in the final review (notes-sync, notes-hook, tests, tests/lib.sh)
- 15f8b20 fix(guard): ask before writing the vault's .gitignore and .gitattributes
- 9ddc793 docs(notes): document the vault tools, sync throttle and allow list (README, SKILL.md, meeting-notes-run comment)

Earlier hardening kept intact: pre-pull in-progress-operation check, autostash marker, tracked-work/ refusal, awk header fix.

## Per finding

1. INDEX.md. notes-sync adds `/INDEX.md` (anchored: a subfolder INDEX.md is an ordinary note; notes-index only generates the root one) to `.git/info/exclude` next to `.sync-notice`, and exits 3 when `git ls-files -- INDEX.md` is non-empty.
   Tests: test_notes_sync_keeps_index_md_out_of_commits, test_notes_sync_refuses_when_index_md_is_tracked.
2. Post-staging check. After `g add -A`: `g diff --cached --name-only --no-renames | grep -qiE '^(work/|index\.md$)'` -> `g reset -q`, exit 3. Case-insensitive grep also catches `Work/`, `WORK/`, `index.md`.
   Tests: test_notes_sync_refuses_work_file_unignored_by_negation (`work/*` + `!work/foo.md`), test_notes_sync_refuses_case_variant_of_work (on macOS `Work/` is already ignored through core.ignorecase, so it passes before and after; it covers Linux).
3. Scan bypasses. The scan now uses `g diff --cached -U0 --no-color --text --no-ext-diff --no-textconv --src-prefix=a/ --dst-prefix=b/`.
   Tests: test_notes_sync_scans_file_with_nul_byte, test_notes_sync_scan_ignores_diff_attributes_and_noprefix (`* -diff` in .gitattributes plus `diff.noprefix=true`).
4. Silent stall. On a hit notes-sync writes `$gitdir/notes-sync.secret-notice`: the date, `file:line` lines (never the value), and how to allow a false positive. `--pull-only` does not touch it. It is removed only after a full run whose scan found nothing (or had nothing staged). notes-hook session-start prints it after `.sync-notice`. Escape hatch: `.git/info/notes-sync-allow`, one vault-relative path per line (exact match, `grep -qxF`); hits in a listed file are skipped. This is the simplest form; the trade-off is that a listed file is no longer scanned at all. Documented in the script header, the notice text, README and SKILL.md (agents told never to add entries).
   Tests: test_notes_sync_secret_hit_leaves_lasting_notice_without_value, test_notes_sync_allow_list_skips_listed_paths_only, test_notes_hook_session_start_prints_secret_notice.
5. Nudge text now: "Store what is worth keeping in memory/ (work facts in work/memory/), or say there is nothing." Assertion in test_notes_hook_stop_nudges_once_when_files_edited_and_nothing_stored updated; SKILL.md quotes it.
8. policy.json writeAllowedExcept += `~/Notes/.gitignore`, `~/Notes/.gitattributes` (exclusion is case-folded, so `.GITIGNORE` asks too).
   Test: test_agent_guard_paths_vault_git_control_files_ask (`~/Notes/notes/x.md` still none).
9. notes-hook run_quiet: Popen with start_new_session=True; on timeout (or any exception while waiting) `_kill_group` sends SIGTERM to the group (bash runs its EXIT trap, so the lock is removed), waits 3 s, then SIGKILL to the group for anything left.
   Test: test_notes_hook_timeout_kills_whole_group_and_frees_lock (stub takes the lock, sets the trap, then `out="$(sh -c '... exec sleep 37')"` like the pull; run_quiet is called with timeout 1 through SourceFileLoader, so no test-only env knob was added).
11. README: tools/bin row lists notes-index, notes-sync, notes-hook and says meeting-notes-run writes into `$NOTES_DIR/work/Meetings` (vault must exist, no Trilium). New "Notes vault" section: NOTES_DIR default ~/Notes, work/ git-ignored and enforced, INDEX.md generated and excluded, secret notice and allow file, hook behaviour. Trilium MCP docs untouched.
13. tests/lib.sh new_env unsets NOTES_DIR, NOTES_SYNC_BIN, NOTES_INDEX_BIN, GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM and the four GIT_AUTHOR/COMMITTER variables. There is no other copy of new_env (focus.sh sources lib.sh).
   Test: test_notes_hook_new_env_clears_vault_and_git_variables.
SKILL.md: "after each write" -> "after a write, at most once a minute"; INDEX.md described as capped (~100 lines), listing described files, undescribed ones counted per folder.
6. meeting-notes-run TO VERIFY block: added the `--allowedTools` only adds allow rules / defaultMode "auto" / `--permission-mode dontAsk` or deny rules item. Command unchanged.

## RED (tests written first, run against the old scripts)

```
$ bash focus.sh <worktree> notes_sync
  FAIL: INDEX.md not in .git/info/exclude
  FAIL: INDEX.md reached the remote
  FAIL: exit code (expected '3', got '0')            # tracked INDEX.md, negation rule
  FAIL: work/ reached the remote
  FAIL: exit code (expected '1', got '0')            # NUL byte, -diff/noprefix
  FAIL: file and line are named (... output was: )
  FAIL: secret notice missing
  FAIL: pull-only run deleted the secret notice
  FAIL: listed path was reported
  FAIL: listed path does not block (expected '0', got '1')
  ...
61 passed, 20 failed
$ bash focus.sh <worktree> notes_hook
  FAIL: secret notice is printed
  FAIL: first call nudges (... got '...memory/, or say there is nothing.')
  FAIL: a process of the sync group survived
  FAIL: .../vault/.git/notes-sync.lock should not exist
  FAIL: new_env leaves no test variable set (got ' NOTES_DIR NOTES_SYNC_BIN NOTES_INDEX_BIN GIT_CONFIG_GLOBAL ...')
40 passed, 5 failed
$ bash focus.sh <worktree> agent_guard_paths
  FAIL: vault git control file asks: ~/Notes/.gitignore (expected 'ask', got 'none')
  FAIL: vault git control file asks: ~/Notes/.gitattributes (expected 'ask', got 'none')
  FAIL: vault git control file asks: ~/Notes/.GITIGNORE (expected 'ask', got 'none')
31 passed, 3 failed
```

## GREEN

```
notes_sync: 81 passed, 0 failed
notes_hook: 45 passed, 0 failed
agent_guard_paths: 34 passed, 0 failed
notes_index: 16 passed, 0 failed
layout: 180 passed, 0 failed
notes_run: 51 passed, 0 failed
$ bash tests/run.sh
1381 passed, 0 failed
```

## Concerns

- Allow list granularity is whole-file: a later real secret in an allow-listed file is not caught. Chosen as the simplest safe form; per-line hashes would be the next step if needed.
- The post-staging check is case-insensitive, so on Linux a vault folder named `Work/` (or a root `index.md` note) makes notes-sync refuse with exit 3 rather than sync it. This is deliberate (fail closed).
- Exclude entry is `/INDEX.md` (anchored), not bare `INDEX.md`, so subfolder INDEX.md notes still sync; the staging check also matches only the root file.
- Guard residual: nested `.gitattributes`/`.gitignore` in vault subfolders (e.g. `~/Notes/notes/.gitattributes`) cannot be listed exactly in writeAllowedExcept and remain writable by agents. Items 2 and 3 make notes-sync robust against them (negation rules caught after staging; `--text --no-textconv --no-ext-diff` ignore diff attributes), but a nested `.gitignore` can still hide a non-work file from sync (availability, not leakage).
- Item 9 relies on bash running its EXIT trap on SIGTERM (verified by the test stub, which mirrors notes-sync's lock/trap/command-substitution pattern). If a member ignores SIGTERM for over 3 s, SIGKILL follows and the lock then falls back to the 5-minute stale window.
- Not pushed. Untracked docs/superpowers spec and plan left untouched.
