# SDD ledger — plan: docs/superpowers/plans/2026-12-01-notes-memory-files.md

Spec: docs/superpowers/specs/2026-12-01-notes-memory-files-design.md (reachable; copied untracked into this worktree)
Worktree: /Users/bartek/Developer/ai-setup-notes-files, branch feat/notes-memory-files (from master 230480c). No push, no merge, no install.sh.
Carried over: working-tree change in tests/test_layout.sh (deleted agent-memory-smoke test) is applied here, uncommitted; it will be committed with the first task that touches that file.

## Scope of this run (ruling)
Ruling: execute Tasks 1-5 and 9b in this session — they are repo-only and testable. — Tasks 0 and 6 need OpenCode V2 on the work laptop; 7-9 touch ~/Notes (a separate repo, pushes, work laptop); 10 depends on the Task 9 user gate and runs ./install.sh; 11-13 are user/homelab actions. — Cost if wrong: the user runs the remaining tasks in a later session.

## Pre-flight scan
| Pair / task | Produces vs consumes | Finding |
|---|---|---|
| 1 -> 3 | notes-index CLI vs notes-hook calling it | consistent: `notes-index [--root] [--max-lines]` |
| 2 -> 3 | notes-sync `--pull-only`, exit codes vs notes-hook | consistent |
| 3 -> 5 | `notes-hook claude <session-start|post-tool|stop>` vs settings.json commands | consistent |
| 3 -> 6 | `notes-hook session-start|after-write|before-stop` | consistent (Task 6 not run here) |
| 4, 5, 10 | all edit tests/test_layout.sh | sequential, no conflict; Task 10 later rewrites assertions Tasks 4-5 add only for the new setup |
| 2 vs Task 7 | refuse when work/ not ignored vs .gitignore created in Task 7 | ordering fine |
| 9b vs 10 | meeting tools still use Trilium until 9b | ordering fine |
| Task 1 | tests vs code | agree |
| Task 2 | tests vs code | agree; ambiguity: "work/ not ignored" when work/ does not exist (the Mac) |
| Task 3 | tests vs code | agree |
| Task 4 | single file + layout test | agrees |
| Task 5 | guard test may need policy edit | self-consistent; `~/Notes` in additionalDirectories unverified in Claude Code docs |
| Task 9b | tests/test_notes_run.sh changes vs agent rewrite | agrees; implementer reads meeting tools first |
Test function names `test_notes_*`: run.sh sources every test file into one shell; names must not collide with existing `test_notes_run_*`.

Ruling: notes-sync requires the `work/` ignore rule whether or not the directory exists (check with `git check-ignore -q work/x`) — spec says the folder is never committed and the Mac has no work/ — cost if wrong: a vault without the rule gets exit 3 until the rule is added.
Ruling: Task 5 uses `~/Notes` in permissions.additionalDirectories as the spec says; the implementer verifies in Claude Code docs whether `~` expands and reports — cost if wrong: one config line to change.
Ruling: implementers commit on the feature branch as the plan's commit steps say (the user asked for execution of the plan) — no push.

## Models
Implementers and reviewers: sonnet. Final review: opus.

## Progress
Task 1: implemented eba0128 (base 230480c); review: spec OK, 2 Important (tests) -> fix loop
Task 1: minor (deferred): undescribed-folder summary untested and says "1 notes"; folded `>`/`|` descriptions indexed literally; INDEX.md written 0600; parse_frontmatter tag forms only CLI-tested
Task 1: fix round 1/5 (2 addressed, 0 open; commits eba0128..6de65a5)
Task 1: complete (commits 230480c..6de65a5, review clean)
Task 2: implemented c1c8dd0 (base 6de65a5), DONE_WITH_CONCERNS: extra autostash-reapply conflict handling (reset --hard HEAD, edit kept in stash), .sync-notice in .git/info/exclude, keyword regex broader than brief, no shellcheck -> to reviewer
Task 2: review: spec OK, 1 Critical (reset --hard wipes an unfinished manual merge; hooks run the script automatically), 2 Important (autostash notice deleted next run; tracked work/ files still pushed) -> fix loop
Task 2: Ruling: also fix Minor #4 (secret scan bypass: an added line starting `++ ` is read as a file header) in the same round — spec anti-goal "secrets never land in a commit" makes it load-bearing — cost if wrong: one extra small change
Task 2: minor (deferred): silent exit 0 when commit fails; SSH options only cover connect time, HTTPS has no timeout, GIT_SSH_COMMAND overrides core.sshCommand; stale-lock race between two runs and `.git` as a file; untracked-file-overwrite pull failure repeats with misleading message
Task 2: fix round 1/5 dispatched (3ba445b); controller ran test_notes_sync_* 5x: 53/53 each time. Implementer saw 3 unidentified failures once in a full-suite run that did not recur — to final review (possible flaky test outside notes_sync)
Task 2: fix round 1/5 (4 addressed, 0 open; commits c1c8dd0..3ba445b)
Task 2: complete (commits 6de65a5..3ba445b, review clean)
Task 2: minor (deferred): manual-rebase regression test passes on old code too (does not stage a resolution); notice after a left-over autostash does not say how to recover (git stash pop/drop)
Ruling (Task 3 dispatch): notes-hook finds notes-index/notes-sync next to itself, with env overrides NOTES_INDEX_BIN / NOTES_SYNC_BIN for tests — the plan says "stubbed through PATH" and "by path next to itself" which conflict; overrides satisfy both — cost if wrong: two env vars to rename.
Task 3: implemented 1a3e3d0 (base 3ba445b), DONE, 14 tests / full suite 1287 pass
Task 3: complete (commits 3ba445b..1a3e3d0, review clean, 0 Critical/Important)
Task 3: minor (deferred): state counters lose updates under parallel hooks (no flock; worst case one extra nudge); bad state value types break counting for the session; non-UTF-8 INDEX.md silently dropped (use errors=replace); session start can take up to 20 s (pull 10 s + index 10 s); sanitized session ids can collide; one timing-based test (poll 3 s + sleep 0.5 s) and no test that after-write returns fast while sync runs
Task 4: implemented 48839bd (base 1a3e3d0), DONE; commit includes the carried deletion of the smoke-script layout test (ruling). Concern: skill says it replaces AGENTS.md sections that still exist until Task 10 (branch is not installed meanwhile)
Task 4: complete (commits 1a3e3d0..48839bd, review clean, 0 Critical/Important)
Task 4: minor (deferred, fix in cutover Task 10 when AGENTS.md is rewritten): SKILL.md says sync runs "after each write" (it is throttled to once a minute); nudge condition worded as "files edited" without "outside the vault / nothing written to the vault"; replaced sources named without paths; tag vocabulary called "fixed" yet allows new tags; layout test checks frontmatter shape only
Task 5: implemented 2087c3a (base 48839bd), DONE_WITH_CONCERNS: ~ in additionalDirectories unverified in docs; guard policy gained key writeAllowed (only ~/Notes/memory and ~/Notes/work/memory) + check in tools/lib/agent_guard/rules.py decide_path — spec says the guard must allow writes to $NOTES_DIR (whole vault), narrower than spec; two install-test assertions SessionStart length 1 -> 2
Task 5: review: spec ❌ (guard allows only memory dirs, spec says whole $NOTES_DIR), 2 Important (symlinked allow root widens guard to its target; whole-vault allow must exclude .git) -> fix loop
Task 5: Ruling: allow the whole vault `~/Notes` (spec is binding) but exclude `~/Notes/.git` and `~/Notes/.obsidian` (Obsidian plugins are executable JS) — those keep asking; require the lexical path under the lexical root AND the real path under the real root — cost if wrong: edits to Obsidian config or vault .git prompt the user
Task 5: open item for Task 10 live check: `~` in permissions.additionalDirectories is unverified in the docs; confirm in a real Claude Code session, else write an absolute path from install.sh
Task 5: minor (deferred): guard-install tests assert `SessionStart length == 2` (fragile; better check the herdr command present); secret-named files in the vault pass the allow (same as projects)
Task 5: fix round 1/5 dispatched (35d7fd3)
Task 5: fix round 1/5 (3 addressed, 1 open — .git/.obsidian exclusion is case-sensitive: `~/Notes/.GIT/config` passes on case-insensitive macOS; commits 2087c3a..35d7fd3)
Task 5: Ruling: also fix the Minor off-by-one in the vault-root check (a vault root linked to its parent such as ~/Notes -> $HOME would widen the allow to HOME) in round 2 — same function, security guard — cost if wrong: one extra condition
Task 5: out-of-scope (deferred, for final review): the same case-sensitivity gap exists in the guard's existing protectedPaths, aiSetup.paths and secretPaths matching on case-insensitive APFS (e.g. ~/.SSH) — pre-existing
Task 5: re-reviewer reported the Claude Code auto-mode classifier blocked its experiments; its verdicts come from code reading
Task 5: fix round 2/5 dispatched (82c4e4b)
Task 5: fix round 2/5 (2 addressed, 0 open; commits 35d7fd3..82c4e4b)
Task 5: complete (commits 48839bd..82c4e4b, review clean)
Task 9b: implemented 7d7491a (base 82c4e4b), DONE_WITH_CONCERNS: claude flags in the runner unverified by a real run; 'already processed' decided by the agent (prompt-level); TRILIUM_MCP lines left in README/SECRETS for the cutover; one assertion in test_layout.sh NOTE_ID->NOTE_PATH
Task 9b: review: spec OK, verdict Approved but 1 Important (Write/Edit unscoped: a headless run may write wherever cwd/--add-dir reach, the transcript folder gets write rights, prompt injection via a transcript) -> fix loop
Task 9b: Ruling: also fix Minor "fixed-string, Grep tool, literal match" wording of the already-processed check in the agent — it decides duplicate notes — cost if wrong: one prompt line
Task 9b: minor (deferred): file-name sanitising covers only / and : (not \ ? * " < > |, leading dot, long titles, NFD/NFC) and the collision rule handles one collision only; runner creates work/Meetings even where work/ is absent; the already-processed test asserts prompt text only
Task 9b: open for final review: `.gitignore` of ~/Notes must contain work/ (Task 7, user-run); real headless claude run of the runner is unverified
Task 9b: fix round 1/5 dispatched (d585945); residual: --add-dir may give the transcript folder write access; real headless run unverified
Task 9b: fix round 1/5 (2 addressed, 0 open; commits 7d7491a..d585945)
Task 9b: complete (commits 82c4e4b..d585945, review clean)
Final review: no Critical; 6 Important; branch verdict: needs ONE fix wave (items 1-5 blocking)
Ruling: fix wave also takes the cheap items 8 (guard: add ~/Notes/.gitignore and .gitattributes to writeAllowedExcept), 9 (notes-hook: kill the whole process group on the pull timeout so the lock is not left held), 11 (README tools/bin row and NOTES_DIR), 13 (unset leaked env in tests' new_env), the two inaccuracies in SKILL.md ("after each write", "lists every file") and the TO-VERIFY note for item 6 in meeting-notes-run — all small, same files — cost if wrong: a few extra lines to review
Ruling: item 6 (runner permission mode `dontAsk`/deny rules) is documented in the runner's TO-VERIFY checklist, not changed blind — it cannot be verified without a real headless run — cost if wrong: the unverified run may be more permissive than intended until Task 10's live check
Ruling: `~` in permissions.additionalDirectories stays as the spec says; verify live in Task 10 — cost if wrong: extra permission prompts only
Ruling: items 7, 10, 12 and the other Minors stay deferred (later tasks / live check)
Final fix wave: 7ba4862, 15f8b20, 9ddc793 (DONE_WITH_CONCERNS): allow-list is per whole file; check after staging is case-insensitive (fails closed on Linux for Work/ or index.md); exclude entry is /INDEX.md; nested .gitignore/.gitattributes not guard-listable; process-group kill relies on SIGTERM then SIGKILL after 3 s
Final fix wave re-review: findings 1,4,5,6,8,9,11,13 + SKILL wording addressed; 2 (quoted-path bypass of post-staging check: use diff -z) and 3 (BWK awk cuts a record at NUL: strip NULs before awk) remain open
Ruling: no second fix wave (skill rule): the two residual safety fixes are left open and surfaced to the user with the exact fix — the branch is not merged and nothing is installed, so nothing leaks meanwhile — cost if wrong: until fixed, a secret after a NUL on one line, or a work file with a quote in its name under a negation rule, could slip into a sync

## Session 2 (work laptop, Linux, opencode v2.4.3 at /home/linuxbrew/.linuxbrew/bin/opencode)
Scope ruling: this session does the 2 open safety fixes in notes-sync, then Task 0 (done below) and Task 6. Tasks 7-9 (touch ~/Notes, user gates), 10-13 stay with the user.
Task 0: DONE (sources: opencode.ai/docs/build/plugins/server + strings from the v2.4.3 binary). Findings:
- Plugin shape: `export default { id, setup(ctx) }` (as agent-guard). Hooks: `ctx.tool.hook("execute.after", cb)`, `ctx.session.hook("prompt", cb)`, `ctx.session.hook("context", cb)`.
- execute.after event: `{tool, input, status: "completed"|"error", sessionID, agent, messageID, id, result|error}`; edit-type tools are named `edit`, `write`, `patch` (path field of `input` unverified: accept filePath|path|file_path; patch may carry several paths).
- Idle: event `session.idle` `{sessionID}` (also `session.status` `{sessionID, status:{type:idle|busy|retry}}`) via `ctx.event.subscribe({types:["session.idle"], signal})` (async iterable; abort on cleanup).
- No dedicated session-start event found. Use first `prompt` hook per sessionID (runs once at admission) to run `notes-hook session-start` and inject with `ctx.session.instructions.entry.put({sessionID, key, value})` (marked experimental in the docs).
- Follow-up message: `ctx.session.synthetic({sessionID, text})` or `ctx.session.prompt({sessionID, text})`. Nudge sent once per session (notes-hook state already enforces).
- Caveat: `opencode --help` hung in this environment (do not run it without a timeout); real-session check (Task 6 step 4) stays a user live check.
Fix2 (final-review findings 2 and 3, quoted-path bypass and NUL cut): 10e27cf, DONE_WITH_CONCERNS: NUL test cannot show RED on gawk/mawk here (shimmed mawk; BWK awk absent); name with embedded newline remains a blind spot. notes_sync 92/92. Full suite 1360 pass / 32 fail, baseline at 180d660 is 1349 / 32 -> the 32 agent-guard failures are pre-existing on this Linux laptop, not caused by this branch (to investigate separately).
Note: claude/settings.json is modified in the working tree by Claude Code itself (key order, verbose true->false); not ours, do not commit.
Task 6: implemented b52a457 (base 10e27cf), DONE, 12 tests; full suite 1361/32 (32 = baseline)
Task 6: review: spec OK, 3 Important (session-start 2 s timeout drops the index and is never retried; vacuous tests from shared module state; after-write SIGTERM at 2 s can skip state save) -> fix loop
Task 6: Ruling: Important 3 is documented in the header, not fixed — the 2 s per-call limit is a binding constraint — cost if wrong: on a very large vault one after-write may not refresh INDEX.md until the next call
Task 6: Ruling: also fix Minor 1 (setup try/catch) and Minor 3 (header assumptions) in round 1 — same file, cheap
Task 6: minor (deferred): hook registrations not disposed on reload; pathOf single path / relative path vs cwd; no resubscribe if the iterator ends; before-stop spawned on every idle; FIFO eviction re-injects; notes-hook never prunes per-session state files in ~/.local/state/notes-hook
Task 6: fix round 1/5 dispatched (b52a457)
Task 6: fix round 1/5 (3 Important + 2 Minor addressed, 0 open; commits b52a457..df6a962); re-review clean
Task 6: complete (commits 10e27cf..df6a962, review clean)
Task 6: minor (deferred): a 2nd prompt during entry.put can start session-start again (call remember(started) before put); attempts comment wording; orphaned sleep 30 from a test stub; the hang test does not prove the child is killed
Task 6: open for the user (live check): real OpenCode session must show the index in context, an edit under ~/Notes updates INDEX.md, one nudge at the end. Unverified: path field in execute.after input, instructions.entry.put, session.synthetic, whether the prompt hook is awaited (a hung hook could delay the first prompt up to 20 s).
Remaining plan: Tasks 7-9 (~/Notes, user gates), 10 (install.sh cutover), 11-13.
Follow-up fixes: 824e90b (plugin: mark session started before entry.put, put-race test, hang test proves kill) and 5dd6332 (tests/lib.sh exports TMPDIR under ~/.cache when it is unset or under /tmp: agent-guard allows /tmp as a temp root, so the 32 "failures" were Linux sandboxes under /tmp, not a guard bug). Controller verified: tests/run.sh 1393 passed, 0 failed. Branch HEAD 5dd6332, not pushed.
Task 9 (work laptop): step 2 done (60 work episodes -> work/memory), step 3 done (113 of 118 Trilium work notes -> work/, 5 containers skipped; 16 personal notes -> vault proper; JS note not exported, permission denied for work/Topics; 3 ai-setup notes with work-overlay mentions held back, untracked). Vault pushed through c394ac8.
Task 10: implemented 6492bc9 on feat/notes-cutover (base 447c4d0), DONE, 1388/0; review: spec OK, 0 Critical/Important, 3 Minor (nudge counts only file-edit tools not Bash edits; test jq one-liner fragile). Controller ran install.sh with the private overlay: agent-memory and trilium pruned from ~/.claude.json (state file listed both), opencode/kilo regenerated, trilium-notes skill and agent-memory-smoke removed; simulated session-start against ~/Notes returns the index (15.9k chars).
Task 10: open for the user: live check in a fresh Claude Code session in ~/Notes and in OpenCode V2 (index in context, write under memory/ updates INDEX.md, one nudge at the end). feat/notes-cutover not pushed or merged.

## Session 2 (cont.) — merge, Task 11
- feat/notes-cutover fast-forwarded into master and pushed (464fe3e). Install on the work laptop done earlier; the live checks in Claude Code and OpenCode V2 passed (user confirmed: agents use the memory, INDEX.md regenerates).
- Held-back personal files (Zettlekasten/ai-setup.md and the two install.sh overlay notes) were already committed and pushed by a vault sync; user approved (tool names only). The JavaScript VM-realm note exported to personal `Programming Languages/javascript/` without the employer PR link. First manual notes-sync on the work laptop: exit 0, vault at d8b953b, in step with origin.
- Task 11 step 1 done: `tools/lib/notes-sync.plist.tpl`, `notes-sync.service.tpl`, `notes-sync.timer`, README "Sync timer". Timers are NOT installed on this laptop; the user installs them by hand per the README. Step 2 (manual sync on the Mac, vaults match, no work/ on the Mac) is the user's, on the Mac.
- Task 12 (naboo shutdown, OpenAI key, AAR-31, worktree 1c471e7d) and Task 13 (work backup target) are the user's: Task 12 from the Mac, not run here.

## Task 13 — work backup (done on the work laptop)
- User chose the company-hosted Bitbucket (remote URL is in ~/Notes/work/.git/config only, not in the repo). `notes-sync --work` added: syncs `work/` as its own repo; refuses unless work/ is its own top level and its remote differs from the personal vault's; secret scan still applies; 5 tests (1402/0).
- `~/Notes/work` initialised as a repo (branch master) and pushed once (9028f82, 217 files). First scan: 4 hits. 3 false positives (a C# variable, the word Secret in a title, a Kafka response line) and one real 10-char password in a captured request body, redacted to [REDACTED] in memory/sentry-sb-webapp-b6c-registration-403-is-modsecurity-waf-not-pam-api.md. All four paths are in `.git/info/notes-sync-allow` (whole-file skip: a later real secret in those files would not be caught).
- Timer for work/: templates `tools/lib/notes-sync-work.service.tpl` and `notes-sync-work.timer`; NOT installed on this laptop yet (user installs; work laptop only).
