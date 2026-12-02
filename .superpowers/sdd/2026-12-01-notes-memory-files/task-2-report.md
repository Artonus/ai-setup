# Task 2 report: notes-sync

Built tools/bin/notes-sync (bash, set -u, executable) and tests/test_notes_sync.sh (11 tests, local bare remotes under $T, no network/ssh).

TDD: RED run (script missing): 13 pass / 25 fail, exit 127 everywhere. GREEN: 11 notes_sync tests, 0 fails. Full `bash tests/run.sh`: 1232 passed, 0 failed.

Behaviour: refuse exit 3 via `git check-ignore -q work/x`; mkdir lock .git/notes-sync.lock (stale >5 min via find -mmin); pull --rebase --autostash only when an upstream exists; rebase conflict -> rebase --abort, .sync-notice, exit 2; autostash re-apply conflict (git exits 0 there) -> reset --hard HEAD, edit stays in git stash, notice, exit 2; --pull-only stops after pull; secret scan on staged diff prints file:line only, unstages, exit 1; commit `sync`; push (-u origin HEAD when no upstream); no remote skips push. .sync-notice is added to .git/info/exclude so it is never committed. Pull/push network failures warn on stderr and exit 0.

Files: tools/bin/notes-sync, tests/test_notes_sync.sh. tests/test_layout.sh untouched.

Concerns: shellcheck not installed, not run (bash -n passes). Extra test added for the autostash conflict path. The keyword secret regex allows junk between keyword and `:`/`=` (e.g. `token_name = ...`, `password:`), slightly broader than the brief.

## Fix round 1
Changes in tools/bin/notes-sync: (1) before pulling, exit 2 with a notice and touch nothing when MERGE_HEAD, CHERRY_PICK_HEAD, REVERT_HEAD, rebase-merge/apply, unmerged files or a detached HEAD exist; the autostash reset --hard now runs only when this run's pull added a stash entry. (2) the stash sha is recorded in .git/notes-sync.stash; while that stash exists later runs exit 2 and keep .sync-notice. (3) exit 3 when `git ls-files -- work/` is non-empty. (4) the awk scan treats `+++ ` as a file header only between `diff --git` and the first `@@`.
New tests: leaves_unfinished_manual_merge_alone, leaves_manual_rebase_alone, second_run_keeps_stash_and_notice, refuses_when_work_files_are_tracked, blocks_secret_on_line_starting_with_plus_plus.
RED against old code (same harness): plus_plus 2 fails, manual_merge 3, work_tracked 2, second_run 2. manual_rebase passed on old code too (kept as a regression guard; reviewer's exact repro not reproduced by my setup).
GREEN: `bash /tmp/ns-h2.sh` PASS=53 FAIL=0. Full `bash tests/run.sh`: 1247 passed, 0 failed (one earlier full run showed 3 failures that did not recur in two reruns; not identified, no failure text captured).
