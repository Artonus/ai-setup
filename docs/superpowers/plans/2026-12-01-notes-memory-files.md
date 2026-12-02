# Notes and memory as files Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace `agent-memory` and the Trilium notes with Markdown files in `~/Notes`, read and written by agents through hooks and a skill, synced through GitHub, with work notes kept out of git.

**Architecture:** Three small scripts in `tools/bin` (`notes-index`, `notes-sync`, `notes-hook`) hold all logic. A Claude Code hook config and an OpenCode V2 plugin only call `notes-hook`. A `notes` skill carries the rules; `AGENTS.md` shrinks to a pointer. The vault in `~/Notes` is prepared and migrated by operational tasks with user checkpoints.

**Tech Stack:** bash, Python 3.9+ standard library only (macOS system Python), git, jq, Node (OpenCode plugin and its test), the plain-bash test suite in `tests/`.

**Spec:** `docs/superpowers/specs/2026-12-01-notes-memory-files-design.md`

## Global Constraints

- `NOTES_DIR` defaults to `~/Notes` on every machine: scripts use `${NOTES_DIR:-$HOME/Notes}`. No other root.
- `work/` inside it is git-ignored and never committed, pushed or pulled. Only `Projects/VOCS` is work content.
- `INDEX.md` is generated, about 100 lines, git-ignored. Frontmatter fields: `description` (one sentence), `tags`, `updated` (date).
- The sync commit message is `sync`. Never force-push. On a rebase conflict abort and leave files untouched.
- Python is 3.9-compatible and stdlib only (`from __future__ import annotations`). Tests run with `bash tests/run.sh`.
- No new service. Work notes never reach a personal GitHub repo or personal device. Secrets never land in notes or commits.
- Global rule: commit steps run only when the user asked for commits in the executing session; keep commits small and conventional.
- Changes to the AI setup follow `modifying-ai-setup` and ship through `./install.sh`.
- Destructive steps (shutting down `agent-memory`, deleting vault files, removing MCP servers) wait for the user's confirmation.

## Review Focus

- `notes-sync` run while `work/` is not git-ignored: must refuse (exit 3) and commit nothing.
- Names with spaces and Polish letters (`Programming Languages/`, `Zettlekasten/Żółć.md`) in index and sync.
- The 450 existing notes have no frontmatter, and some files are empty or malformed: the index must not crash.
- Two sessions fire sync at once: a lock prevents a second run; a stale lock does not block forever.
- The Stop hook must not loop: honor `stop_hook_active` and nudge at most once per session.
- Every hook is fail-open: missing `~/Notes`, bad stdin or a slow network exits 0 quickly and never blocks the session.
- Session start must stay fast: the pull has a short network timeout.

## File Structure

| File | Responsibility |
|---|---|
| `tools/bin/notes-index` | Build `INDEX.md` from frontmatter (python) |
| `tools/bin/notes-sync` | Pull, secret scan, commit, push, conflict handling (bash) |
| `tools/bin/notes-hook` | One entry point for session start, after-write, before-stop; Claude adapter (python) |
| `shared/skills/notes/SKILL.md` | Rules: layout, frontmatter, recall, store |
| `claude/settings.json` | Hooks and `additionalDirectories` |
| `opencode/plugins/notes/index.js` | OpenCode V2 plugin calling `notes-hook` |
| `tests/test_notes_index.sh`, `test_notes_sync.sh`, `test_notes_hook.sh`, `test_notes_opencode.sh` | One test file per unit |
| `tests/test_layout.sh`, `shared/AGENTS.md`, `claude/mcp.json`, `opencode/opencode.json`, `kilo/kilo.json`, `README.md`, `SECRETS.md` | Cutover edits |

---

### Task 0: Verify the OpenCode V2 plugin API (work laptop)

**Files:** none changed; findings go into the header comment of `opencode/plugins/notes/index.js` in Task 6.

- [ ] **Step 1:** On the work laptop, confirm `opencode --version` is a V2 build and read its plugin docs (`opencode.ai/docs/plugins`, or `opencode --help`).
- [ ] **Step 2:** Write down, with exact event names and payload fields: the session-start event, the tool-finished event with the edited file path, and the session idle/stop event with a way to send a follow-up message. Also how the existing `agent-guard` plugin (`opencode/plugins/agent-guard/index.js`) marks its own V2 assumptions.
- [ ] **Step 3:** If no stop or follow-up event exists, record that Task 6 ships session start and after-write only, and the nudge is skipped for OpenCode.

### Task 1: `notes-index`

**Files:** Create `tools/bin/notes-index`, `tests/test_notes_index.sh`.

**Interfaces:** Produces `notes-index [--root DIR] [--max-lines N]` (default root `${NOTES_DIR:-~/Notes}`, N=100). It writes `<root>/INDEX.md` atomically and prints its path. Importable functions: `parse_frontmatter(text: str) -> dict` (keys `description: str`, `tags: list[str]`, `updated: str`; `{}` when missing or malformed) and `build_index(root: Path, max_lines: int = 100) -> str`.

Index format: one line per note, `- <relative path> — <description> [tag, tag]`. Order: `memory/`, then `work/memory/`, then the rest by `updated` descending, then path. Notes without `description` are not listed; they are summed per top-level folder as `- <folder>/ — N notes without description (search with rg)`. When over the limit, the last line is `- … N more notes (use rg)`. Skipped: dot-directories, `INDEX.md`, `Templates`, `Excalidraw`, `Files`, `docs`. `work/` is included only if the directory exists.

- [ ] **Step 1: Write the failing tests** in `tests/test_notes_index.sh`, building fixture vaults under `$T`:
  - `test_notes_index_lists_described_notes_with_tags`: a note with `description: Retry job owner` and `tags: [billing]` yields a line containing `Retry job owner [billing]`.
  - `test_notes_index_puts_memory_before_other_notes`.
  - `test_notes_index_respects_max_lines`: 150 described notes, `--max-lines 100` gives at most 100 lines and a last line containing `more notes`.
  - `test_notes_index_survives_malformed_input`: an empty file, a note with unterminated frontmatter, `Zettlekasten/Żółć notatka.md`, a folder `Programming Languages/` give exit 0 and no crash.
  - `test_notes_index_work_only_when_present`: no `work/` means no `work/` lines; with `work/memory/x.md` it is listed.
  - `test_notes_index_skips_itself_and_dot_directories`.
- [ ] **Step 2:** Run `bash tests/run.sh 2>&1 | grep -A2 notes_index`. Expected: FAIL (script missing).
- [ ] **Step 3:** Implement `tools/bin/notes-index` (executable) to the interface above; parse frontmatter by hand (no YAML library), tolerate `tags: [a, b]` and `tags: a, b`.
- [ ] **Step 4:** Run `bash tests/run.sh`. Expected: all `test_notes_index_*` pass, no other test regresses.
- [ ] **Step 5: Commit** `feat(notes): add notes-index`.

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

### Task 4: Skill `notes`

**Files:** Create `shared/skills/notes/SKILL.md`; modify `tests/test_layout.sh`.

**Interfaces:** Produces skill name `notes`. Frontmatter `description` triggers on: recalling or storing facts, asking what was decided or learned, saving notes, anything about `~/Notes`.

- [ ] **Step 1: Write the failing test** `test_layout_notes_skill_exists_with_frontmatter` in `tests/test_layout.sh`: the file exists, starts with `---`, has `name: notes` and a `description:` line.
- [ ] **Step 2:** Run the suite. Expected: FAIL.
- [ ] **Step 3:** Write the skill. Content: layout and `NOTES_DIR`; frontmatter fields; recall procedure (read the injected index, `rg` names, descriptions and tags, read only matching files); store rules (one fact per file, edit in place, dated, work content under `work/`, never secrets, no deletion without confirmation); the vocabulary rule for tags (reuse existing tags); when a session has nothing worth storing it says so in one line. Link the old rules it replaces: Memory and Notes sections of `shared/AGENTS.md` and `shared/skills/trilium-notes`.
- [ ] **Step 4:** Run the suite. Expected: PASS.
- [ ] **Step 5: Commit** `feat(skills): add notes skill`.

### Task 5: Claude Code wiring

**Files:** Modify `claude/settings.json`, `tests/test_layout.sh`, `tests/test_agent_guard_paths.sh` if the guard asks about the vault.

**Interfaces:** Consumes `~/bin/notes-hook` (linked by `install.sh` from `tools/bin`). Produces hooks: `SessionStart` (matcher `^(startup|resume|clear|compact|fork)$`) running `"$HOME/bin/notes-hook" claude session-start`; `PostToolUse` (matcher `Write|Edit|MultiEdit|NotebookEdit`) running `... claude post-tool`; `Stop` running `... claude stop`; `permissions.additionalDirectories` containing `~/Notes`.

- [ ] **Step 1: Write the failing tests:** `test_layout_settings_register_notes_hooks` (three hooks present with those commands), `test_layout_settings_allow_notes_directory`, and in the guard tests `test_agent_guard_paths_allow_vault_writes`: `agent-guard check-path write ~/Notes/memory/x.md` and `~/Notes/work/memory/x.md` give no `ask` or `deny`.
- [ ] **Step 2:** Run the suite. Expected: FAIL (at least the first two).
- [ ] **Step 3:** Edit `claude/settings.json`; keep the existing `PreToolUse` guard and the `SessionStart` herdr entry untouched. If the guard test fails, add the vault path to the allowed paths in `shared/agent-guard/policy.json`.
- [ ] **Step 4:** Run the suite, including `test_install` and `test_agent_guard_install` (the `--no-guard` copy must keep the new hooks). Expected: PASS.
- [ ] **Step 5: Commit** `feat(claude): register notes hooks`.

### Task 6: OpenCode V2 plugin

**Files:** Create `opencode/plugins/notes/index.js`, `tests/notes_plugin_opencode.test.mjs`, `tests/test_notes_opencode.sh`.

**Interfaces:** Consumes Task 0 findings and `notes-hook`. Produces a V2 plugin (shape as `opencode/plugins/agent-guard/index.js`) that: at session start injects the output of `notes-hook session-start` as instructions; after a write or edit tool finishes calls `notes-hook after-write --session ID --path P`; on idle calls `notes-hook before-stop` and, when it prints a block JSON and a follow-up message API exists, sends its `reason` once. The header comment lists every V2 API assumption.

- [ ] **Step 1: Write the failing test** `tests/notes_plugin_opencode.test.mjs`, modelled on `tests/agent_guard_opencode.test.mjs`, with a fake `notes-hook` (`NOTES_HOOK_BIN`): session start injects the fake output; a write event calls `after-write` with the path; a failing `notes-hook` never throws. Wrap it in `tests/test_notes_opencode.sh` like `test_agent_guard_opencode.sh`.
- [ ] **Step 2:** Run the suite. Expected: FAIL.
- [ ] **Step 3:** Implement the plugin; fail-open on every error, 2 s timeout per call (same as `agent-guard`).
- [ ] **Step 4:** Run the suite. Expected: PASS. Then on the work laptop, open a real OpenCode session and confirm the index appears in context and an edit under `~/Notes` updates `INDEX.md`.
- [ ] **Step 5: Commit** `feat(opencode): add notes plugin`.

### Task 7: Prepare the vault (`~/Notes`, its own repo)

**Files:** `~/Notes/.gitignore`, `~/Notes/memory/.gitkeep`, `~/Notes/CLAUDE.md`.

- [ ] **Step 1:** Add to `~/Notes/.gitignore`: `work/`, `INDEX.md`, `.sync-notice`, `.obsidian/workspace.json`. Create `memory/` with `.gitkeep`.
- [ ] **Step 2:** Replace `~/Notes/CLAUDE.md` with a short pointer to the `notes` skill (the skill is the single source of rules).
- [ ] **Step 3:** Run `notes-index` and `notes-sync --root ~/Notes --pull-only`; run `notes-sync` only after the user has read `git status` and agreed. Expected: exit 0; the full-tree secret scan finds nothing (the user expects no secrets in the listed files).
- [ ] **Step 4: Commit in the vault repo** `chore(notes): prepare vault for agent memory`.

### Task 8: Move `Projects/VOCS` into `work/` (order matters)

- [ ] **Step 1:** On the work laptop, `git pull` in `~/Notes`, then `cp -R "Projects/VOCS" work/Projects/VOCS` (create `work/` first). Verify with `diff -r`. Expected: no differences.
- [ ] **Step 2:** Only after step 1, on the Mac: `git rm -r Projects/VOCS`, commit `chore(notes): move VOCS to work`, delete any local leftovers, push through `notes-sync`.
- [ ] **Step 3:** On the work laptop, pull again. Expected: `Projects/VOCS` is gone from the tracked tree and `work/Projects/VOCS` is intact. The history on GitHub is not rewritten.

### Task 9: Migrate memory content (user checkpoint)

- [ ] **Step 1 (Mac):** Export the two `personal` episodes of `agent-memory` into `memory/*.md`: one file per episode, `description` from the episode name, body unchanged.
- [ ] **Step 2 (work laptop only):** Export the `work` episodes into `work/memory/*.md` the same way. Do not read their content on the Mac.
- [ ] **Step 3:** Export Trilium notes newer than 2026-10-03 into the vault as Markdown with frontmatter; work notes only on the work laptop, into `work/`.
- [ ] **Step 4:** Show the user counts and folder lists (not contents of `work/`) and wait for approval before Task 10.

### Task 9b: Meeting notes into the vault

**Files:** Modify `shared/agents/meeting-notes.md`, `tools/bin/meeting-notes-run`, `tools/bin/meeting-notify` and `tests/test_notes_run.sh` as needed; read the other `meeting-*` tools first to find every Trilium dependency.

**Interfaces:** Produces meeting notes as Markdown files at `$NOTES_DIR/work/Meetings/YYYY-MM-DD <title>.md` (my call: meetings are work, so they stay out of git; the user may redirect). Frontmatter: `description`, `tags`, `updated`, and `transcript: <filename>` which replaces the Trilium `#transcript` label for the "already processed" check. Open items from the previous meeting are read from the previous file of the same series. The agent's closing report line `NOTE_ID: <Trilium note id>` becomes `NOTE_PATH: <absolute path>`; the Todoist step is unchanged.

- [ ] **Step 1:** Update the tests in `tests/test_notes_run.sh` (and any test of the notifier) to expect `NOTE_PATH` and a file under `work/Meetings/`; add `test_notes_run_skips_transcript_already_in_vault`. Run the suite. Expected: FAIL.
- [ ] **Step 2:** Rewrite the agent and the runner for files; remove every Trilium mention from the meeting tools.
- [ ] **Step 3:** Run the suite. Expected: PASS. Run the runner once on a short test transcript and check the resulting file and its frontmatter.
- [ ] **Step 4: Commit** `feat(meeting): write meeting notes into the vault`.

### Task 10: Cutover in `ai-setup`

**Files:** Modify `shared/AGENTS.md`, `claude/mcp.json`, `opencode/opencode.json`, `kilo/kilo.json`, `tests/test_layout.sh`, `README.md`, `SECRETS.md`; delete `shared/skills/trilium-notes`, `tools/bin/agent-memory-smoke`.

The user decided that everything lives in the vault, meeting notes included, so after Task 9b both the `agent-memory` and the `trilium` MCP entries and their `AGENT_MEMORY_*` and `TRILIUM_MCP_*` documentation are removed.

- [ ] **Step 1: Rewrite the tests** that describe the old setup: drop the `agent-memory` MCP and basic-auth assertions and the Memory-section assertion in `tests/test_layout.sh`; add `test_layout_agents_md_points_to_notes_skill`, `test_layout_no_agent_memory_or_trilium_mcp_entries`, `test_layout_trilium_skill_removed`. The working-tree change that already removes the smoke-script test stays.
- [ ] **Step 2:** Run the suite. Expected: the new tests FAIL.
- [ ] **Step 3:** Replace the Memory and Notes sections of `shared/AGENTS.md` with one short section pointing to the `notes` skill; remove the `agent-memory` entries and `AGENT_MEMORY_*` documentation; delete the Trilium notes skill and the smoke script.
- [ ] **Step 4:** Run the suite, then `./install.sh --dry-run` and `./install.sh`. Expected: PASS; the old `agent-memory` MCP entry is pruned from `~/.claude.json`.
- [ ] **Step 5:** Start a fresh Claude Code session in `~/Notes`: the index is in context, writing a file under `memory/` updates `INDEX.md`, and a task that edits files and stores nothing gets one nudge at the end. Repeat on OpenCode V2 (work laptop).
- [ ] **Step 6: Commit** `feat(memory): switch agent memory and notes to files in ~/Notes`.

### Task 11: First sync and timer

**Files:** Create `tools/lib/notes-sync.plist.tpl`; modify `README.md`.

- [ ] **Step 1:** Add a `launchd` template that runs `notes-sync` every 15 minutes, and document installing it (macOS) and the `systemd` timer equivalent for the work laptop. The user installs it.
- [ ] **Step 2:** Run one manual `notes-sync` on each machine and confirm both vaults match, with `work/` absent on the Mac.

### Task 12: Decommission (user confirms each step)

- [ ] **Step 1:** Ask the user, then shut down the `agent-memory` stack on the homelab (`naboo`) and revoke the OpenAI key used only by it.
- [ ] **Step 2:** In Linear, close AAR-31 as superseded; remove the stopped worktree with `claude rm 1c471e7d`.

### Task 13: Work backup (2026-12-02, morning)

- [ ] **Step 1:** With the user, pick a backup target for `work/` approved by the company and add it as the last step of the setup. Not decided in advance.

---

## Self-review

- **Spec coverage:** layout, `work/` ignore, index, skill, hooks, sync, migration, cutover and decommission all have tasks; the librarian agent is second stage and out of this plan; semantic search is out. Gap found while writing: the meeting-notes agent depends on Trilium, handled as an open decision in Task 10.
- **Types and names:** `notes-hook` subcommands and `notes-index` / `notes-sync` flags match across Tasks 1–6.
- **Proportion:** tasks give signatures, contracts and test names; bodies are left to the implementer.
