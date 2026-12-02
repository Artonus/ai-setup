# Consolidate task tracking on Linear Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove Todoist from the ai-setup repo and make the meeting-notes agent propose tasks to Linear (Jira by default when the work overlay is installed).

**Architecture:** Two independent tasks: (1) drop the Todoist MCP and docs and pin Linear in its place, (2) rewrite the meeting-notes agent's task section and the `meeting-notes-run` prompt, with their tests. Tests are bash scripts run by `tests/run.sh`.

**Tech Stack:** bash, jq, Markdown, JSON config.

**Spec:** `docs/superpowers/specs/2026-12-02-consolidate-task-tracking-design.md`

## Global Constraints

- Change the AI setup only in this repo, then run `install.sh` (`modifying-ai-setup` skill). On the work machine run it with `AI_SETUP_OVERLAY` set.
- No new dependency, MCP server or service.
- Conventional commits, no co-author trailer. Small, focused commits.
- Jira config in the work overlay is not touched.
- `tests/test_layout.sh`, `tests/test_agent_guard_install.sh` and `claude/settings.json` already have unrelated uncommitted changes: stage only your own hunks (`git add -p`), never `git add -A`.
- The report's last two lines stay `NOTE_TITLE:` / `NOTE_PATH:` (a script parses them).

## Review Focus

- Without the work overlay the agent must not ask Linear-or-Jira: it uses Linear (tested by agent text assertion).
- As a subagent or unattended run it creates no tasks, in either tracker (prompt test).
- No `todoist` string remains anywhere outside `docs/` history and `.claude/worktrees` (final grep).

---

### Task 1: Remove Todoist configuration and docs

**Files:**
- Modify: `opencode/opencode.json:16-20`, `kilo/kilo.json:12-16` (delete the `todoist` server block)
- Modify: `SECRETS.md:29,34`, `README.md:74`
- Modify: `/Users/bartek/Notes/Zettlekasten/ai-setup.md:33,34,54`
- Test: `tests/test_layout.sh:124-128`

**Interfaces:**
- Produces: `opencode.json` and `kilo.json` with `linear` and no `todoist` server.

- [ ] **Step 1: Replace the test.** In `tests/test_layout.sh` rename `test_layout_opencode_declares_todoist_with_automatic_oauth` to `test_layout_opencode_declares_linear_and_not_todoist`. Assertions: `.mcp.servers.linear.url == "https://mcp.linear.app/mcp"` and `disabled == false`; `.mcp.servers.linear | has("headers") | not` (OAuth); `.mcp.servers | has("todoist") | not`. Add the same `has("todoist") | not` check for `kilo/kilo.json` (`.mcp.todoist` path: check the file's actual top-level key first).
- [ ] **Step 2: Run** `bash tests/run.sh layout` (or `bash tests/test_layout.sh`, whichever `run.sh` supports). Expected: FAIL on the no-todoist assertions.
- [ ] **Step 3: Delete the `todoist` blocks** from both JSON files; keep valid JSON (`jq . file`).
- [ ] **Step 4: Docs.** `SECRETS.md`: change the table row to `| Linear MCP (OpenCode) | Opens the browser on first use, or `opencode mcp auth linear` |` and drop "Todoist, " from the Claude Code line (keep Google Calendar). `README.md:74`: remove `todoist` and "and" so it reads "`linear` (OAuth in the browser on first use; ...)". Note file: remove Todoist from lines 33 and 34 and the `opencode mcp auth todoist` sentence on line 54 (replace with `opencode mcp auth linear`).
- [ ] **Step 5: Run** the layout test again. Expected: PASS.
- [ ] **Step 6: Commit** `feat(tasks): drop Todoist MCP and docs, keep Linear` (the note lives in `~/Notes`, which syncs separately; do not commit it here).

### Task 2: meeting-notes proposes Linear or Jira

**Files:**
- Modify: `shared/agents/meeting-notes.md:69-79,94` (section "Todoist: the user's own action items", report paragraph, Never list)
- Modify: `tools/bin/meeting-notes-run:6,39`
- Test: `tests/test_layout.sh:254`, `tests/test_notes_run.sh:25,55-64`

**Interfaces:**
- Produces: report section named **Proposed tasks** (replaces **Proposed Todoist tasks**); the prompt text `Do NOT create any tasks`.

- [ ] **Step 1: Update the tests first.**
  - `tests/test_layout.sh:254`: assert the agent contains `Proposed tasks`, `Linear`, `Jira`, `work-tracker`, and does not contain `Todoist` (use the file's existing assert helpers; add a negative check with `grep -qi todoist`).
  - `tests/test_notes_run.sh`: rename `test_notes_run_prompt_forbids_todoist` to `test_notes_run_prompt_forbids_task_creation`, assert the prompt contains `Do NOT create any tasks` and `Proposed tasks`; change the fake agent's output line 25 to `Proposed tasks: none`.
- [ ] **Step 2: Run** both scripts. Expected: FAIL.
- [ ] **Step 3: Rewrite the agent section** as "Tasks: the user's own action items" with these rules: find who the user is from the tracker's user info (Linear `whoami`; Jira when used); pick the user's items including carried-over open ones; **tracker default**: Jira when the work overlay is installed (detect: the `work-tracker` skill or the Jira MCP is available), following `work-tracker`; otherwise Linear (team `AAR`, project `Prywatne`) without asking; as the main session show the list with each item's default tracker, let the user switch an item to the other one, create only confirmed tasks (due date if said; description with meeting title and note path), search the chosen tracker for duplicates first; as a subagent create nothing and return **Proposed tasks**, each marked with its default tracker; if no tracker is available, list the items and say so. Update the Report paragraph and the Never bullet ("Create a task in any tracker the user has not confirmed...").
- [ ] **Step 4: Update `meeting-notes-run`**: header comment line 6 to "must NOT create tasks", and in `PROMPT_TEMPLATE` replace both Todoist phrases with `Do NOT create any tasks; list them under "Proposed tasks" in your report instead.`
- [ ] **Step 5: Run** `bash tests/run.sh`. Expected: all PASS, apart from failures that already existed before this plan (record them first with a run on a clean checkout of master).
- [ ] **Step 6: Final check.** `grep -rIl -i todoist . --exclude-dir=.git --exclude-dir=worktrees --exclude-dir=docs` returns nothing. Then run `install.sh` (with `AI_SETUP_OVERLAY` on the work machine) and `opencode mcp list` shows `linear` and no `todoist`.
- [ ] **Step 7: Commit** `feat(meeting-notes): propose tasks to Linear, or Jira with the work overlay`.

### After merge (user steps)

- Disconnect the Todoist connector in claude.ai settings.
- Optional: ask the agent to copy open Todoist tasks into Linear before disconnecting.
- Restart the long-running `opencode` service so the MCP set refreshes (see memory note on OpenCode MCP changes).
