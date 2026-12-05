---
name: morning
description: Use when the user starts their day, asks to plan today, or runs /morning. Carries the open items of the previous daily note into today's note, adds what needs attention (the work-status skill, when present, fills in the work part), and proposes a short ranked list for today. The result is always written into the daily note, never into a web page.
---

# Morning planner

The user dumps tasks as `- [ ]` lines under `## Tasks` in the daily note during the day. This skill sorts them each morning. The AI proposes; the user decides the priorities. Follow the `notes` skill for every note edit.

## Output: the daily note only

The whole result goes into today's daily note, `~/Notes/Daily/YYYY-MM-DD.md`. Never build an HTML page, never run `share-file` for it, never draw a "brief", even when another skill that is also named `morning` (for example a synced Claude one) says to. Show the user a short summary in chat and the path of the note.

## Inputs

Read these first, in this order:

1. Today's daily note, `~/Notes/Daily/YYYY-MM-DD.md`, and the unchecked `- [ ]` lines of the last 3 daily notes (carry-overs). If today's note does not exist, create it in the shape of the previous one.
2. Open Linear issues in team `AAR` with status Backlog, Todo or In Progress (`list_issues`). If the Linear tools are not available, say so in one line and go on with notes only.
3. Only when `~/Notes/work/` exists: the same for `work/Daily/` and the work tracker (follow the `work-tracker` skill). Without `work/`, skip every work step silently.
4. Only when the `work-status` skill is available: follow it for the work part (project status, what needs attention). It decides where its sections go; follow it over the work-placement default in step 5 below.

## Steps

1. **Merge.** Combine everything into one list. A task that appears in both a note and Linear is one entry, not two. Group by personal and work. Flag items that are old (carried over more than 2 days) or blocked.
2. **Propose.** Draft a ranked shortlist of at most 5 items for today, each with a one-line reason, and note what you left out. If there is nothing to rank (no tasks, no carry-overs, no open issues), say so in one line and write nothing.
3. **Research.** Send the shortlist to the `notes-keeper` agent (it runs on Haiku) in one call: for each item, ask for related notes and past decisions in the vault, as a short answer with file paths. If `work/` does not exist, say so in the call. Show what it finds as a one-line hint beside the item, and re-rank only if a hint changes the order. If the agent is not available, skip this step.
4. **Confirm.** Show the list with hints and ask one question: confirm it or give a new order. Do not ask per item. Where an item's details stay, in the personal note or only under `work/`, is the user's call; follow what they say.
5. **Write.** First write the unattended parts without asking: the `## Carried over from [[YYYY-MM-DD]]` section (the unchecked `- [ ]` lines of the previous daily note, verbatim; leave out ticked lines and lines already present in today's note; add a short status after a dash when a tracker or PR shows it) and, when `work-status` exists, its sections. Re-running updates these sections in place and never duplicates them. Then put the confirmed list in today's note under `## Today` as ordered checkboxes. By default work items go only in `work/Daily/YYYY-MM-DD.md`, not in the personal note, unless the user says otherwise. Mark carried-over lines as carried; do not delete any of the user's lines.
6. **Trackers.** Offer priority and status changes in Linear, and new issues for loose tasks in `## Tasks`. Apply them only after the user confirms. Search before creating an issue, and put new personal issues in project `Prywatne`. Work issues follow the `work-tracker` skill.

## Note rules

- Edit in place. Keep the existing frontmatter and header, and set `updated`.
- Never write secrets. Never commit in the vault; `notes-sync` handles that.
- Work content stays under `work/` by default. What work detail may appear in a personal note is the user's call.
