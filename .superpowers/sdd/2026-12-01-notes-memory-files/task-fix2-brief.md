# Brief: two open safety fixes in tools/bin/notes-sync (+ tests/test_notes_sync.sh)

Context: branch feat/notes-memory-files, HEAD 180d660. notes-sync has a post-staging check (line ~130) and a secret scan on the staged diff (line ~161). The final review left two findings open. Fix both test-first (write failing tests, run `bash tests/focus.sh` style as the existing tests do — see how previous tests run, e.g. `bash tests/run.sh` or the `focus.sh` mentioned in .superpowers/sdd/2026-12-01-notes-memory-files/final-fix-report.md; find focus.sh with `git ls-files | grep focus`), then fix.

## Finding 2: quoted-path bypass of the post-staging check
`g diff --cached --name-only --no-renames | grep -qiE '^(work/|index\.md$)'` reads git's quoted output: a path with a quote, tab, backslash or (with core.quotePath) non-ASCII char is printed as `"work/we\"ird.md"` so `^work/` no longer matches and a work file staged by a negation rule (`work/*` + `!work/we"ird.md`) gets committed.
Fix: use `-z` and match on NUL-separated records, e.g. `g diff --cached --name-only -z --no-renames | grep -qziE '^(work/|index\.md$)'` (verify with GNU grep AND note that macOS BSD grep lacks `-z`: the repo must work on macOS, so prefer a portable form such as `tr '\0' '\n'` before grep, accepting that a name with an embedded newline is the only remaining blind spot; or use python/awk with RS="\0" if it is portable). Test: a vault with `.gitignore` containing `work/*` and `!work/we"ird.md` (and a second case with a Polish letter plus quote), file staged -> exit 3, nothing committed, nothing reached the remote.

## Finding 3: awk cuts a record at a NUL byte in the secret scan
BWK awk (macOS) and mawk treat NUL as end of string, so a line `harmless\0password=abcdefgh12` loses the part after NUL and the scan misses the secret. Fix: strip NULs from the diff stream before awk (`tr -d '\0'`), keep `--text`. Test: a file with `harmless<NUL>password: hunter2hunter2` -> exit 1 and the notice names file:line. (The existing test_notes_sync_scans_file_with_nul_byte covers a NUL on a different line; add the same-line case. It must fail first on your machine's awk or, if your awk handles NUL, force `awk=mawk`/`original-awk` if installed — otherwise document in the report that the RED could not be shown and why.)

## Rules
- Match the style of the surrounding code. No new dependencies. Do not commit unless the plan said so: commit as `fix(notes): close quoted-path and NUL gaps in notes-sync` (conventional, NO Co-Authored-By, no "Generated with" line).
- Do not push. Do not touch ~/Notes. Never spawn subagents.
- Run `bash tests/run.sh` at the end and report the pass/fail counts.
- Write your full report to .superpowers/sdd/2026-12-01-notes-memory-files/task-fix2-report.md and return only: status (DONE/DONE_WITH_CONCERNS/BLOCKED), commit sha, one-line test summary, concerns.
