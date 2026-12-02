# Consolidate task tracking on Linear (design)

Date: 2026-12-02. Size: small change. Status: draft, waiting for approval.

## Intent and why

Tasks live in Todoist, Linear and (at work) Jira. The user rarely uses Todoist (quick notes for later),
and does not use Linear by hand yet: only agents do. The user wants one personal tracker that they can
check on a phone and use to add ad-hoc tasks. Linear has a mobile app that does both.

## Goals

- Linear is the only personal tracker (team `Aartuss`, key `AAR`, project `Prywatne`).
- Jira stays the work tracker, only in the work overlay.
- The user can add an ad-hoc task from the Linear mobile app, and agents later sort it.
- No Todoist left in the repo configuration, docs, tests or agents.

## Non-goals and anti-goals

- No replacement for Todoist recurring tasks, reminders or a daily list. The user does not use them.
- No new service, no new dependency, no new MCP server.
- Do not touch the work overlay's Jira setup beyond the meeting-notes choice below.

## Constraints

- Change the AI setup only in this repo, then run `install.sh` (`modifying-ai-setup` skill).
- The claude.ai Todoist connector is account level. Only the user can disconnect it.

## Approaches

1. **Linear only, drop Todoist (picked).** One tracker, one habit, mobile app available.
2. Keep both, Todoist for personal capture and Linear for project work. Rejected: this is the split that
   already goes unused, and it needs a rule for what goes where.

## Decisions

- **Phone capture:** the user adds tasks in the Linear app to team `AAR`. Agents sort new issues into
  `Prywatne` or elsewhere when they see them. (Builder's call: use the team's triage inbox if Linear
  supports it for this team; otherwise the default Backlog status is enough.)
- **meeting-notes agent:** it proposes the user's own action items as tracker tasks and creates only
  the ones the user confirms. If the work overlay is installed, the default tracker is Jira (following
  the `work-tracker` skill) and the agent shows that default when it asks for confirmation, so the user
  can switch an item to Linear. Without the overlay it uses Linear and does not ask. As a subagent it
  creates nothing and returns **Proposed tasks**, each marked with its default tracker. Duplicate search
  runs in the chosen tracker first.
- **Removal:** delete Todoist from `opencode/opencode.json`, `kilo/kilo.json`, `SECRETS.md`, `README.md`,
  `tests/test_layout.sh`, `tests/test_notes_run.sh`, `tools/bin/meeting-notes-run`,
  `shared/agents/meeting-notes.md`, and the `ai-setup` note in `~/Notes/Zettlekasten/ai-setup.md`.
- **User steps (not automated):** disconnect the Todoist connector in claude.ai. Optionally copy open
  Todoist tasks into Linear (the agent can do this on request).

## Left to the builder

- How the meeting-notes agent detects the work overlay (likely: the `work-tracker` skill or the Jira
  MCP is available). Pick the simplest check and test both cases.
- Exact wording of the proposed-tasks report lines that `meeting-notes-run` parses; update its test
  with them.
