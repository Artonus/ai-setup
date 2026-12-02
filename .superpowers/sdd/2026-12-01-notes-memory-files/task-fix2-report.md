# task-fix2 report
Status: DONE_WITH_CONCERNS
- Finding 2: post-staging check now `git diff --cached --name-only -z --no-renames | tr '\0' '\n' | grep -qiE ...` (portable, no grep -z). Remaining blind spot: names with an embedded newline. Two tests added (quote; Polish letters + quote); both RED before the fix (exit 0, pushed), GREEN after.
- Finding 3: `tr -d '\0'` before awk in the secret scan. Test test_notes_sync_scans_secret_after_nul_on_same_line added (forces mawk via PATH shim when installed). RED could not be shown: this machine's gawk and mawk 1.3.4 both keep bytes after NUL, so the test passed before the fix. BWK awk is not installed.
- Tests: notes-sync 92 passed, 0 failed. Full tests/run.sh: 1360 passed, 32 failed; all failures are test_ag_* (agent-guard/install) tests, none in notes tests; not investigated against baseline.
