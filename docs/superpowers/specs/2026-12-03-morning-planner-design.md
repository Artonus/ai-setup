# Morning planner (design)

Date: 2026-12-03. Size: small change. Status: draft, waiting for approval. Issue: AAR-33.

## Intent and why

The user wants to dump tasks through the day and have an AI turn them into a short, prioritised to-do list each
morning. The prioritising is the point: the user decides what matters today, the AI does the sorting and the
bookkeeping.

## Goals

- A `/morning` skill, run by hand, shared by Claude Code and OpenCode (`shared/skills/morning/`).
- Capture is a plain `## Tasks` section in the daily note: one `- [ ] task` line each. No new tool to learn.
- The skill covers personal and work tasks in one pass.

## Non-goals and anti-goals

- No scheduler, timer or notification in this change (a later nudge is possible).
- No new service, MCP server or dependency.
- Work content stays under `work/` by default. What work detail appears in a personal note is the user's call.
- No silent changes to the trackers: the skill proposes, the user confirms.

## Approaches

1. **Manual skill (picked).** Cheap, interactive, no infrastructure.
2. Skill plus a scheduled draft (launchd/systemd, like `notes-sync`). Deferred until the skill proves useful.
3. Cloud-scheduled agent. Rejected: cannot read local notes, no interactive prioritising.

## Design

Inputs, read in this order:
1. Today's daily note (`~/Notes/Daily/YYYY-MM-DD.md`) and the unchecked `- [ ]` lines from the previous few daily
   notes (carry-overs).
2. Open Linear issues in team `AAR` (Backlog, Todo, In Progress), when the Linear tools are available.
3. Work overlay only: the same for `work/Daily/` and the work tracker (Jira), through the `work-tracker` skill.

Steps:
1. Merge into one list. Drop duplicates, group by personal and work, flag items that are old or blocked.
2. Propose a ranked shortlist of at most 5 items for today, each with a one-line reason. Say what was left out.
3. Research: send the shortlist to the `notes-keeper` agent (Haiku) for related notes and past decisions; show them as hints.
4. Ask the user to confirm or reorder (one question, not one per item).
5. Write the result into today's daily note as `## Today` (ordered checkboxes). Work items go in
   `work/Daily/YYYY-MM-DD.md` by default; the user may override where details stay. Carried-over lines are marked, not deleted.
6. Offer tracker updates (priority, status, new issues for loose daily-note tasks) and apply them only after
   confirmation, following the Linear rules in `AGENTS.md` (search before create, project `Prywatne`).

Rules for the note edits: edit in place, keep the existing frontmatter and header, set `updated`, never delete
the user's lines, no secrets. Follow the `notes` skill.

## Calls made (builder's call, change if wrong)

- `## Tasks` is the capture section name and `## Today` the output section name.
- The shortlist cap is 5.
- The daily note filename and header follow the existing `Daily/` notes. The skill creates the note if missing,
  copying the shape of the previous one.
- `work/Daily/` is the work counterpart; it does not exist on this machine, so work steps are skipped there.

## Left to the builder

Exact SKILL.md wording, wiring in `install.sh` and tests (`tests/test_layout.sh` style), via the
`modifying-ai-setup` skill.
