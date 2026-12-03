---
name: notes
description: Use when recalling or storing facts, when the user asks what was decided or learned, asks to save or find a note, or mentions anything about ~/Notes. Agent memory and the user's notes both live as Markdown files in ~/Notes. Use proactively after a decision, a non-obvious fix, a gotcha, a stated preference or research worth keeping.
---

# Notes and memory in ~/Notes

Agent memory and the user's notes are Markdown files in one vault, `~/Notes` (override with `$NOTES_DIR`). The vault is its own git repo, synced through GitHub. This skill is the single source of rules; `AGENTS.md` only points here.

## Layout

- `INDEX.md`: generated index, capped at about 100 lines. It lists files that have a description (with their tags); files without one are only counted per folder. Git-ignored. Never edit it.
- `memory/`: facts for agents. Short, dated, one fact per file.
- `work/`: work notes and work memory. Git-ignored, exists only on the work laptop. Same shape inside: `work/memory/` and topic folders.
- Topic folders (existing): the user's personal notes.

Every file starts with frontmatter:

```yaml
---
description: One sentence saying what the file holds.
tags: [tag-one, tag-two]
updated: 2026-12-01
---
```

## Recall

At session start the hook injects the index and these rules. Do not ask the user for facts that are already stored.

1. Read the injected index. If it is missing, read `~/Notes/INDEX.md`.
2. Search names, descriptions and tags: `rg -i "<term>" ~/Notes --glob '*.md'`.
3. Read only the files that match. Do not read the whole vault.

## Store

- One fact per file. Put agent facts in `memory/`, notes in the best-fitting topic folder.
- Work content goes under `work/`, never outside it.
- Search first. When a fact changes, edit the file in place and set `updated`. Git keeps the history.
- Write dated, plain sentences that name their subject ("As of 2026-12-01 the billing retry job is owned by team Beta.").
- Reuse existing tags from the index. Add a new tag only when none fits, and keep it short and lowercase.
- Never store secrets, tokens or credentials.
- Never delete or move a note without the user's confirmation.
- Do not commit or push in the vault. `notes-sync` pulls, scans for secrets, commits as `sync` and pushes after a write, at most once a minute.
- Skip trivia, temporary debugging output and anything already stored.

When a session has nothing worth storing, say so in one line. The stop hook nudges once when files were edited outside the vault and nothing was written to the vault: "Store what is worth keeping in memory/ (work facts in work/memory/), or say there is nothing."

## Delegate to notes-keeper

The `notes-keeper` agent runs on a small model and keeps vault work out of your context.

- Send it recall that needs searching or reading several notes; it returns a short answer with paths.
- Send it vault upkeep: frontmatter and tags, wiki-links and backlinks, duplicates, broken links, bulk edits.
- Storing one fact: word the fact yourself (you hold the context), then either write it directly or hand the exact wording to `notes-keeper`.
- A quick `rg` or reading one known note is cheaper done directly.

## Tools

- `notes-index` rebuilds `INDEX.md` (about 100 lines).
- `notes-sync` pulls, scans, commits and pushes. `work/` and `INDEX.md` are never committed. A secret hit stops the sync until it is fixed; the session-start context then shows the file and line. Tell the user; never add entries to `.git/info/notes-sync-allow` yourself.
- `notes-hook` runs both from the session-start, after-write and before-stop hooks.
