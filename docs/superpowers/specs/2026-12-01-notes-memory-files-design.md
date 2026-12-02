# Agent memory and notes as Markdown files (design)

Date: 2026-12-01. Size: project. Status: draft, waiting for approval.

## Intent and why

Memory, notes and tasks are spread over many tools, and two of them hurt:

- The user does not read or maintain what lands in Trilium. The cause is a lack of routine, not
  only the external server.
- `agent-memory` (Graphiti on FalkorDB) calls OpenAI for extraction (`gpt-4.1-mini`) and embeddings
  (`text-embedding-3-small`). It costs real money and shows no benefit yet. Evidence: since
  2026-11-15 the local Claude Code transcripts show one `add_memory` call; the `personal` group holds
  two episodes.

Direction: one plain-file store that the agents read and write with ordinary file tools, with no server,
no per-call model cost and nothing for the user to maintain by hand. The user mostly asks the agent when
they need something, so the store has to be useful to agents first.

## Goals

- One place for agent memory and for the user's notes: the existing vault repository in `~/Notes`
  (`git@github.com:Artonus/Notes.git`, private), on every machine.
- Work notes live in `work/` inside it. That folder is git-ignored, so work notes exist only on the work laptop. Everything else is personal.
- No new service to run. Everything outside `work/` syncs through the private GitHub repository.
- Low token cost: a short index at session start, search before reading, small files.
- The same behaviour in Claude Code and OpenCode.
- Agents actually recall and store: enforced by hooks, not only by text in `AGENTS.md`.

## Non-goals and anti-goals

- Not in scope: tasks (Linear, Jira, Todoist) and the calendar. They are a separate, later cleanup.
- Not in scope now: semantic search. The user's local documentation MCP service may be added later as a search layer over the same files; the files stay the source of truth.
- No access from a phone or from cloud sessions.
- Anti-goal: work notes never reach a personal GitHub repository or any personal device.
- Anti-goal: secrets never land in notes or in a commit. The sync script checks for them and refuses to push.
- Anti-goal: the agent must not need to remember to reindex or to sync.

## Constraints

- Work laptop: programs may be installed, but the company VPN breaks Tailscale there. It needs nothing that depends on Tailscale.
- The global rule "commit only when asked" applies to agents. The sync script is a separate actor and the only exception, limited to the notes repositories.
- Changes to the AI setup follow `modifying-ai-setup` and ship through `install.sh`.
- `agent-guard` must allow writes to `$NOTES_DIR` and must not treat it as a protected path.

## Approaches considered

1. **Everything in Trilium, memory included.** Smallest change (largely a revert of `114a94e`), no OpenAI cost. Rejected: still an external server the user does not use, and weaker for agents than local files.
2. **Markdown files plus Syncthing.** Rejected by the user: one more service to maintain, and it was only needed for machine-to-machine sync.
3. **Markdown files in git, auto-committed and pushed by a script** (chosen). No service. GitHub is the sync and backup target for personal notes. History comes for free, which is a side effect, not a goal.
4. **Keep `agent-memory` and add reminders** (the AAR-31 plan). Rejected for now: it keeps the OpenAI cost and the server.

The user chose approach 3.

## Design

### Layout

One root on every machine: `NOTES_DIR=~/Notes`. The vault already exists (about 450 Markdown files, Obsidian
config, topic folders such as `Cloud`, `Tools`, `Projects`, `Daily`). The whole vault is going to be reorganized.

```
~/Notes/
  INDEX.md      generated, about 100 lines: path + one sentence per note; git-ignored
  memory/       facts for agents: short, dated, one fact per file (new)
  work/         work notes and work memory; git-ignored, exists only on the work laptop (new)
  <topic folders>   the existing vault, reorganized; personal
```

- My call: the existing topic folders stay at the top level and only `memory/` and `work/` are added. The reorganization of the topic folders is a separate step of the migration, decided with the user.
- Inside `work/` the same shape applies (`work/memory/`, topic folders). `INDEX.md` lists `work/` only on the machine that has it.
- Every file starts with frontmatter: `description` (one sentence), `tags`, `updated` (date). Existing notes get it as part of the reorganization.
- A changed fact is edited in place, not appended next to the old one. Git keeps the history.
- The vault's own `CLAUDE.md` is rewritten to point to the `notes` skill; the skill is the single source of rules.
- Obsidian files (`.obsidian/`) stay as they are in git today. Machine-local ones such as `workspace.json` are ignored.

### Components

- **Skill `notes`** (`shared/skills/notes`): formats, naming, how to search and how to edit. Replaces the Memory section of `shared/AGENTS.md` and the `trilium-notes` skill. `AGENTS.md` keeps two or three lines that point to it.
- **Hooks**, one implementation per tool:
  - Session start: pull (personal only), rebuild `INDEX.md`, insert it into the context with a short reminder of the rules.
  - After a write inside `$NOTES_DIR`: rebuild `INDEX.md`, request a debounced sync.
  - Before the work is finished: if the session changed files and stored nothing, send the agent back once ("store what is worth keeping, or say there is nothing"). This replaces AAR-31.
- **Scripts** in `tools/bin`: `notes-index` (builds the index from frontmatter) and `notes-sync`.
- **Agent `librarian`** (second stage, not in the first release): runs in its own context for the migration, periodic cleanup (duplicates, stale facts) and broad questions that need many files.

### Sync (`notes-sync`)

- Personal: `git pull --rebase --autostash`, `git add -A`, `git commit -m "sync"` when there are changes, `git push`, against a private GitHub repository.
- Triggers: the session-start hook, the debounced request after writes, and a timer (`launchd` on macOS) as a fallback.
- Before committing: scan the staged diff for secrets (private keys, tokens, `.env` style lines). On a hit, do not commit; report it.
- On a rebase conflict: abort, leave the files untouched, and write a visible notice for the next session start. Never force-push.
- `INDEX.md` is in `.gitignore` and is rebuilt on each machine, so it cannot conflict.
- Work: `work/` is git-ignored, so it is never committed, pushed or pulled. Any backup of it goes to a place the company approves. Not decided here.
- The repository `Artonus/Notes` already exists and was caught up with the local clone on 2026-12-01 (four commits pushed). Auto-sync starts only after the first reorganization is reviewed by the user.

### Search and read

Search with `rg` over names, `description` and `tags`, then read only the matching files. No MCP in the first release. Frontmatter uses a fixed vocabulary of tags to reduce misses caused by Polish inflection and synonyms.

### Migration

1. Work content already in the vault (at least `Projects/VOCS`; the user decides on the rest) moves to `work/`. Order matters: first make sure the work laptop has its own copy, because a plain `git rm` on the Mac would delete the files from the work laptop at its next pull. Only then remove them from the repository and add `work/` to `.gitignore`.
2. The vault was imported into Trilium on 2026-10-03. Export from Trilium only what is newer than that import, as Markdown into the vault. Keep Trilium read-only until the user has checked the result. Work notes from Trilium are exported on the work laptop only.
3. Export the `work` episodes of `agent-memory` into `work/memory/` on the work laptop. Do not read their content on any other machine. Export the two `personal` episodes into `memory/` the same way.
4. Switch `AGENTS.md`, the skill, the hooks and the MCP config. Remove the `agent-memory` entries and the `trilium` entries (after meeting notes are retargeted, see Known risks) and the `agent-memory-smoke` script and its test only after the user confirms the export.
5. Shut down the `agent-memory` stack on the homelab. This is a destructive step and needs the user's confirmation.

## Parts left to the builder

- The exact hook events and plugin API in OpenCode. The Mac has OpenCode 1.18.34 (V1) while the repo targets V2: confirm which one the user runs.
- Whether Claude Code's built-in project memory (`MEMORY.md`) can be pointed at `$NOTES_DIR`, or has to be switched off.
- Frontmatter field names, the secret patterns and the debounce interval.
- Tests for `notes-index` and `notes-sync` under `tests/`, following the existing layout.

## Known risks

- `shared/agents/meeting-notes.md` and the meeting tools wrote meeting notes into Trilium. Decision (2026-12-01): everything lives in the vault, so meeting notes become Markdown files, by my call in `work/Meetings/`, and the `trilium` MCP entry is removed too. The plan has a task for it before the cutover.
- Work content that was committed earlier (for example `Projects/VOCS`) stays in the git history on GitHub after it moves to `work/`. Moving it does not remove it. Rewriting history is a separate, destructive decision that the user has not made.
- The 2026-10-03 migration plan flagged some vault files as secret candidates (`Tools/Release Please.md`, `Tools/Kubernetes/Secret.md`, `Projects/VOCS/VOCS Performance Improvements.md`, `Projects/PersonalAgent/PersonalAgent.md`, `AI/AI_Devs4.0/*`). The user says they contain no real secrets; this was not verified here. The secret scan in `notes-sync` runs over the full tree on its first run, which is the check.
- The work laptop runs OpenCode V2. The Mac has OpenCode 1.18.34 (the V1 plugin API), and its local OpenCode database has not changed since 2026-11-13, so it is effectively unused there. The OpenCode hook is built for V2; covering the Mac's V1 is out of scope unless the user starts using OpenCode there.

## Decisions from the user (2026-12-01)

- Base directory is `~/Notes`, the existing repository; all notes go there.
- Work notes go to `work/`, git-ignored. Only `Projects/VOCS` is work content; everything else stays personal.
- The work laptop runs OpenCode V2.
- The listed secret-candidate files should contain no secrets.
- The backup of `work/` is postponed to the morning of 2026-12-02, as the last step of finishing the setup.
- The history of work content already pushed to GitHub is not cleaned.

## Open questions for the user

- None at the moment. The backup target for `work/` is decided on 2026-12-02.
