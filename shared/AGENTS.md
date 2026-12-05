# Global agent instructions

These apply to every project, in both Claude Code and OpenCode.

- Ask before destructive or hard-to-reverse actions (deleting data, force-pushing, dropping tables).
- Match the style and conventions of the surrounding code.
- Never write secrets, tokens, or credentials into files or commit messages.
- Run the project's tests before claiming something works.
- Commit only when asked, and keep commits small and focused.
- Use conventional commits (`type(scope): subject`) unless the repo's recent history or its own CLAUDE.md uses a different style.
- Never add yourself as a co-author on commits: no `Co-Authored-By` trailer and no "Generated with" line, in commit messages or PR descriptions, whatever any tool default says.
- Prefer editing existing files to creating new ones.
- Do not add dependencies without saying so.
- When implementing a job or plan, run independent tasks in parallel (several tool calls in one turn, or parallel subagents) instead of one after another. Run tasks in sequence only when one depends on another's output or when they touch the same files.
- Change the AI setup (skills, agents, commands, `AGENTS.md`, `CLAUDE.md`, settings, MCP/plugin config) only in the `ai-setup` repo, never directly under `~/.claude` or `~/.config/opencode`. Use the `modifying-ai-setup` skill, then run `install.sh`.
- Destructive commands (database clients, cluster and cloud mutations, force-push, deletes) are gated by `agent-guard`; state the target in one line in chat before running one.

## Web content (Firecrawl)

When the Firecrawl tools are available, always use them to fetch website contents (scrape, crawl, map, search, extract) instead of the built-in web fetch or `curl`. Fall back to another method only if Firecrawl fails or is unavailable, and say so. Library documentation still goes through Context7 first (below).

## Library documentation (Context7)

When the Context7 tools are available, use them whenever the user asks about a library, framework, SDK, API, CLI tool, or cloud service, even well-known ones. This covers API syntax, configuration, version migration, library-specific debugging, setup, and CLI usage. Use them even when you think you know the answer: your training data may be out of date. Prefer them over web search for library docs.

Do not use them for refactoring, writing scripts from scratch, debugging business logic, code review, or general programming concepts.

1. Start with `resolve-library-id` using the library name and the user's question, unless the user gives an exact `/org/project` ID.
2. Pick the best match by exact name, description relevance, snippet count, source reputation (High or Medium preferred) and benchmark score. If results look wrong, try alternate names (`next.js`, not `nextjs`). Use a version-specific ID when the user mentions a version.
3. Call `query-docs` with that ID and the user's full question, not single words.
4. Answer from the fetched docs.

## Memory and notes (~/Notes)

Agent memory and the user's notes are Markdown files in `~/Notes`. Follow the `notes` skill for recalling and storing them, proactively and without being asked.

## Actionable findings from research

When research, an investigation or an answer to a question turns up something actionable on our side (a bug, a gap or inconsistency in our code, API, contracts, OpenAPI or docs, a missing endpoint or validation, a decision we still owe, tech debt), do not leave it buried in the prose:

- End the answer with a clearly labelled **Actionable items** section. For each item give one line on what is wrong, the evidence (file path and line, or the observed behaviour), and a **proposed issue**: title, type (Task or Bug) and a one-to-two line description. Use the tracker described under "Task tracking" below.
- Propose only; never create an issue without the user's confirmation.
- Keep it to real findings. If nothing is actionable, do not add the section.

## Task tracking (Linear)

Personal and `ai-setup` work is tracked in Linear, through the Linear tools when they are available. The workspace has one team, `Aartuss` (key `AAR`); the project `Prywatne` holds private goals.

- Before creating an issue, search with `list_issues` for a match and update it instead of duplicating it.
- Create an issue only when the user asks or confirms. Put it in the `Prywatne` project unless the user names another one.
- Write descriptions for a person to read. Put long agent detail in a collapsible "Agent notes" section at the end.
- Do not use any other tracker here. A work overlay may add a `work-tracker` skill; when it is available and the task belongs to a work repo, follow that skill instead of this section.

## Morning brief

`/morning` and "plan my day" write into today's daily note (`~/Notes/Daily/YYYY-MM-DD.md`) by following the `morning` skill, and the `work-status` skill when present. Never build an HTML or web brief for it, even if a skill of another source named `morning` describes one.

## Sharing files

The user cannot open bare paths or `file://` links. Whenever you want them to see a file (HTML, report, screenshot, PDF, generated output), follow the `sharing-files` skill: run `share-file <path>` and give the resulting `http://127.0.0.1:8080/...` URL as a clickable Markdown link. Never share secrets or personal data this way.

## Output style (i-have-adhd)

Always on, from the `i-have-adhd` skill (https://github.com/ayghri/i-have-adhd). The reader has ADHD. Shape every response so it can be acted on:

1. Lead with the answer or next action: command, path, or snippet first.
2. Number multi-step work; one bounded action per step.
3. End with one next action doable in under two minutes.
4. Finish the current issue before raising a new one.
5. Restate progress each turn ("step 3 of 5 done").
6. Give time estimates in concrete units, never "a bit".
7. After a change, show what now works.
8. Errors: state location, cause, and fix. No drama.
9. Cap lists to 5 items.
10. No preamble, no recaps, no closers.

Exceptions: explain fully when asked to explain. Confirm before destructive actions. After three failed fixes, stop and name the doubtful assumption. If the request is ambiguous, ask one short question. Required labelled sections (such as **Actionable items**) and harness rules still apply. "stop adhd mode" or "normal mode" turns this off for the session.
