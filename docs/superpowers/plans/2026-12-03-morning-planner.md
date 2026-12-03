# Morning planner Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a `/morning` skill that turns the daily-note task dump into a confirmed, ranked list for the day (AAR-33).

**Architecture:** One shared skill, `shared/skills/morning/SKILL.md`, picked up by the existing `link_children shared skills` step in `install.sh` (no installer change). A layout test pins its frontmatter and the rules the design fixes.

**Tech Stack:** Markdown skill, bash tests in `tests/test_layout.sh`.

**Spec:** `docs/superpowers/specs/2026-12-03-morning-planner-design.md`

## Global Constraints

- Skill lives in `shared/skills/morning/SKILL.md`, frontmatter `name: morning` plus a `description:` line.
- Capture section `## Tasks`, output section `## Today`, shortlist cap 5.
- Work content only under `work/` (`work/Daily/YYYY-MM-DD.md`); never in the personal note.
- Trackers (Linear team `AAR`, project `Prywatne`; Jira through the `work-tracker` skill) change only after the user confirms; search before creating.
- Edit notes in place, never delete the user's lines, set `updated`, no secrets, no commits in the vault (`notes` skill).
- No new dependency, service or MCP server.
- Do not touch the unrelated uncommitted changes in `claude/settings.json`, `tests/test_agent_guard_install.sh` and `tests/test_layout.sh` line 4's existing edit; stage only the files named below, and only commit when asked.

## Review Focus

- Today's daily note does not exist yet: the skill creates it in the shape of the previous note.
- `## Tasks` is empty and there are no carry-overs or open issues: say so in one line, write nothing.
- `work/` is absent (this machine): skip work steps without error.
- Linear tools unavailable: continue from notes only and say so.
- A task appears both in the note and in Linear: merge into one entry, do not duplicate.

---

### Task 1: Layout test for the skill

**Files:**
- Modify: `tests/test_layout.sh` (add after `test_layout_notes_skill_exists_with_frontmatter`)

**Interfaces:**
- Produces: `test_layout_morning_skill_exists_with_rules` using the file's `ok`, `fail`, `assert_contains` helpers.

- [ ] **Step 1: Write the failing test** `test_layout_morning_skill_exists_with_rules`: fails if `shared/skills/morning/SKILL.md` is missing; checks first line is `---`, `^name: morning$`, a `^description: ` line; and `assert_contains` for each of: `## Tasks`, `## Today`, `work/Daily`, `at most 5`, `after the user confirms`.
- [ ] **Step 2: Run** `bash tests/run.sh` (or the layout file alone). Expected: FAIL "missing shared/skills/morning/SKILL.md".

### Task 2: The `morning` skill

**Files:**
- Create: `shared/skills/morning/SKILL.md`

**Interfaces:**
- Consumes: the `notes` skill rules (vault layout, store rules), Linear tools (`list_issues`, `save_issue`), the `work-tracker` skill when present.

- [ ] **Step 1: Write `SKILL.md`.** Frontmatter: `name: morning`, a description starting "Use when the user starts their day, asks to plan today, or runs /morning" and mentioning daily-note tasks and prioritising. Body, in the order of the spec's Design section: inputs (today's note + unchecked `- [ ]` lines of the last 3 daily notes + open `AAR` Linear issues in Backlog/Todo/In Progress + work equivalents when `work/` exists), steps 1-5 (merge and group personal/work, flag old or blocked; ranked shortlist of at most 5 with a one-line reason and what was left out; one confirm-or-reorder question; write `## Today` as ordered checkboxes, work items only to `work/Daily/YYYY-MM-DD.md`, carry-overs marked not deleted; offer tracker updates, applied after the user confirms). Add a short "Edge cases" list covering the five Review Focus lines, and the note-edit rules from Global Constraints. Keep it under about 80 lines.
- [ ] **Step 2: Run** `bash tests/run.sh`. Expected: all pass, including the new layout test.
- [ ] **Step 3: Install.** Find the overlay as `modifying-ai-setup` step 4 says, run `AI_SETUP_OVERLAY=<path> ./install.sh --dry-run` (no `remove stale` for anything unexpected), then without `--dry-run`. Verify `ls ~/.claude/skills/morning/SKILL.md` resolves into the repo.
- [ ] **Step 4: Smoke test.** Add two `- [ ]` lines under `## Tasks` in a scratch copy of a daily note (scratchpad dir, not the vault), run the skill's steps by hand against it, and confirm it asks one confirm question and writes `## Today`.
- [ ] **Step 5: Commit** (only when asked): `git add shared/skills/morning/SKILL.md tests/test_layout.sh docs/superpowers/specs/2026-12-03-morning-planner-design.md docs/superpowers/plans/2026-12-03-morning-planner.md`, message `feat(morning): add /morning daily planner skill`. Note `tests/test_layout.sh` already has an unrelated uncommitted edit; use `git add -p` to stage only the new test.
