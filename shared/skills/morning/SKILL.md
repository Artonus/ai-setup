---
name: morning
description: Use when the user starts their day, asks to plan today, or runs /morning. Turns the tasks they dumped in their daily note, plus open Linear and work-tracker issues, into a short ranked list for today that the user confirms.
---

# Morning planner

The user dumps tasks as `- [ ]` lines under `## Tasks` in the daily note during the day. This skill sorts them each morning. The AI proposes; the user decides the priorities. Follow the `notes` skill for every note edit.

## Inputs

Read these first, in this order:

1. Today's daily note, `~/Notes/Daily/YYYY-MM-DD.md`, and the unchecked `- [ ]` lines of the last 3 daily notes (carry-overs). If today's note does not exist, create it in the shape of the previous one.
2. Open Linear issues in team `AAR` with status Backlog, Todo or In Progress (`list_issues`). If the Linear tools are not available, say so in one line and go on with notes only.
3. Only when `~/Notes/work/` exists: the same for `work/Daily/` and the work tracker (follow the `work-tracker` skill). Without `work/`, skip every work step silently.

## Steps

1. **Merge.** Combine everything into one list. A task that appears in both a note and Linear is one entry, not two. Group by personal and work. Flag items that are old (carried over more than 2 days) or blocked.
2. **Propose.** Draft a ranked shortlist of at most 5 items for today, each with a one-line reason, and note what you left out. If there is nothing to rank (no tasks, no carry-overs, no open issues), say so in one line and write nothing.
3. **Research.** Send the shortlist to the `notes-keeper` agent (it runs on Haiku) in one call: for each item, ask for related notes and past decisions in the vault, as a short answer with file paths. If `work/` does not exist, say so in the call. Show what it finds as a one-line hint beside the item, and re-rank only if a hint changes the order. If the agent is not available, skip this step.
4. **Confirm.** Show the list with hints and ask one question: confirm it or give a new order. Do not ask per item. Where an item's details stay, in the personal note or only under `work/`, is the user's call; follow what they say.
5. **Write.** Put the confirmed list in today's note under `## Today` as ordered checkboxes. By default work items go only in `work/Daily/YYYY-MM-DD.md`, not in the personal note, unless the user says otherwise. Mark carried-over lines as carried; do not delete any of the user's lines.
6. **Trackers.** Offer priority and status changes in Linear, and new issues for loose tasks in `## Tasks`. Apply them only after the user confirms. Search before creating an issue, and put new personal issues in project `Prywatne`. Work issues follow the `work-tracker` skill.

## Note rules

- Edit in place. Keep the existing frontmatter and header, and set `updated`.
- Never write secrets. Never commit in the vault; `notes-sync` handles that.
- Work content stays under `work/` by default. What work detail may appear in a personal note is the user's call.
