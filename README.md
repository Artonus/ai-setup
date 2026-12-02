# ai-setup

My shared Claude Code, OpenCode and Kilo configuration. One repo, installed on personal and work
machines (macOS and Ubuntu). Work-specific config lives in a private overlay and never in
this repo.

## Layout

| Path | What it is |
|---|---|
| `shared/AGENTS.md` | Global rules, linked into both tools |
| `shared/skills/` | One folder per skill, linked into `~/.claude/skills` (OpenCode reads that too) |
| `vendor/anthropic-skills/` | Git submodule of [anthropics/skills](https://github.com/anthropics/skills); each skill in it is linked into `~/.claude/skills` too (a same-named skill in `shared/skills/` wins) |
| `vendor/cloudflare-security-audit-skill/` | Git submodule of [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill); its `security-audit` skill is linked into `~/.claude/skills` (same precedence as above) |
| `shared/agents/`, `shared/commands/` | One file per agent / command, linked into both tools |
| `claude/` | `CLAUDE.md` (imports `AGENTS.md`) and `settings.json` |
| `vendor/mattpocock-skills/` | Git submodule of [mattpocock/skills](https://github.com/mattpocock/skills); the `engineering/` and `productivity/` skills are linked into `~/.claude/skills` (same precedence as above; those superpowers already covers are skipped, see `MATT_SKIP` in `install.sh`) |
| `opencode/` | `opencode.json`, plus optional OpenCode-only `skills/`, `agents/`, `commands/` (linked only into `~/.config/opencode`; a same-named shared agent or command is replaced there) |
| `shared/agent-guard/` | `policy.json` for the agent guard (see below), installed to `~/.config/agent-guard/policy.json` (an overlay's copy is deep-merged on top) |
| `opencode/plugins/` | OpenCode-only plugins; `plugins/agent-guard` is the OpenCode side of the guard, linked into `~/.config/opencode/plugins` |
| `tools/bin/agent-guard` | The guard itself (decision engine plus the Claude Code hook adapter `agent-guard claude`), linked into `~/bin` |
| `kilo/` | `kilo.json` for Kilo (an OpenCode V1 fork, V1 keys: `mcp.<name>` with `enabled`, `permission`, `plugin`), linked into `~/.config/kilo` next to `AGENTS.md` |
| `tools/bin/`, `tools/lib/` | Helper scripts, linked into `~/bin` (put it on `PATH`): the notes vault tools `notes-index`, `notes-sync` and `notes-hook` (see "Notes vault"), and the meeting tools (Ubuntu: PulseAudio, ffmpeg, Whisper). `meeting-rec start\|stop\|status` records a meeting into `~/recordings` (stereo: left = remote, right = your mic, plus a `meeting-*.json` sidecar). `meeting-daemon` serves a Tampermonkey userscript for Google Meet that starts and stops it. `meeting-transcribe` turns recordings into transcripts in `~/notes` (`Me:` / `Remote:` / `Remote N:` via `tools/lib/merge-tracks.py`; optional diarization and notes agent). `meeting-notes-run` writes the meeting note into the notes vault (`$NOTES_DIR/work/Meetings`; the vault must exist), `meeting-notify`, `meeting-cleanup`, `meeting-wer` and `meeting-wer-prep` do the rest, see `docs/asr-eval.md` for choosing a model. Tests: `bash tests/run.sh`; the overlay can add its own tools |
| `overlay.example/` | Template for a private work overlay |

## Install

```bash
git clone --recurse-submodules <repo-url>   # or, in an existing clone:
git submodule update --init
```

Requires bash and, only when you use an overlay with JSON configs, `jq`.

```bash
./install.sh --dry-run   # see what would happen
./install.sh             # do it
./install.sh --uninstall # remove what it created (backups are kept)
./install.sh --no-guard # install without the agent guard (see "Agent guard"); --guard is the default
```

Files already in the way are moved to `<name>.bak.<timestamp>`, never deleted. The installer
records what it created in `~/.local/state/ai-setup/manifest`, so re-running is a no-op,
links for entries you deleted from the repo are pruned, and `--uninstall` touches nothing else.
Anything you changed since (a file put in place of one of our links, an edited generated config)
is no longer "ours": it is backed up on install and left alone by prune and uninstall.

## Work overlay

Keep work config in a separate private directory or repo with the same layout
(see `overlay.example/`) and point the installer at it:

```bash
export AI_SETUP_OVERLAY=~/work/ai-setup-private   # e.g. in your work machine's shell profile
./install.sh
```

- Same-named files replace the base file. Note this means an overlay `shared/AGENTS.md`
  replaces the base one rather than adding to it.
- New entries in `shared/skills|agents|commands/` are added next to the base ones.
- `claude/settings.json`, `opencode/opencode.json` and `kilo/kilo.json` are deep-merged into a generated file:
  objects merge, arrays are unioned (an overlay can add `deny` rules but never drop base ones),
  overlay scalars win.
- A wrong `AI_SETUP_OVERLAY` path or invalid overlay JSON stops the install before anything changes.

## Keeping the public repo clean

- No tokens, keys, or internal URLs. Use `{env:VAR}` (OpenCode) or `${VAR}` (Claude Code MCP).
- `.gitignore` already excludes `overlay/`, `*.local.*`, and `settings.local.json`.
- Optional: run [gitleaks](https://github.com/gitleaks/gitleaks) (`gitleaks detect`) before pushing.

## MCP servers (OpenCode)

`opencode/opencode.json` declares `context7` (key from `CONTEXT7_API_KEY`), `todoist` and `linear` (both OAuth in
the browser on first use; Linear is the tracker for personal work, Jira exists only in the work overlay), `firecrawl` (local via `npx -y firecrawl-mcp`, key from `FIRECRAWL_API_KEY`), `playwright` (local, run with
the globally installed `playwright-mcp`; uses the installed Google Chrome), and `google-calendar`. Google Calendar ships **disabled**: it needs a
Google Cloud project with the Calendar API and Calendar MCP API enabled and a web OAuth client.
Export `GOOGLE_MCP_CLIENT_ID` and `GOOGLE_MCP_CLIENT_SECRET`, set
`mcp.servers.google-calendar.disabled` to `false` in your overlay's `opencode/opencode.json`,
then sign in with `opencode mcp auth google-calendar`.

`opencode serve` starts a full set of local MCP servers for every directory (location) it has
open, so local servers are run from global binaries rather than `npx`, which would keep an extra
npm process per server per directory. Install them with
`npm i -g @playwright/mcp@0.0.83` (plus the overlay's servers). `experimental.location_idle_timeout`
unloads a directory's servers after 15 minutes without session activity (the default is 60).

## OpenCode plugins

`superpowers` is installed through OpenCode's plugin list and tracks the upstream `main`
branch (no version pin), so an upstream change reaches your sessions on the next OpenCode
start. To pin, append a tag: `...superpowers.git#v7.0.0` (V2 needs `v6.4.1` or later). Verify
by asking OpenCode: "Tell me about your superpowers".

Claude Code reads user-scope MCP servers from `~/.claude.json`, not `settings.json`, so
`install.sh` merges `claude/mcp.json` (and the overlay's copy) into that file's `mcpServers`.
Your other servers and Claude Code's own state are left alone; servers removed from the repo are
removed on the next run, and `--uninstall` takes ours back out. `playwright` is a stdio server
started with `npx`, so Node.js must be on `PATH`. Kilo gets the same servers in `kilo/kilo.json`.

## Agent guard

`agent-guard` gates risky agent actions before they run, in OpenCode (the `plugins/agent-guard` plugin) and in
Claude Code (a `PreToolUse` hook in `claude/settings.json` that calls `agent-guard claude`, blocking on failure).
It asks for confirmation on database clients, cluster and cloud mutations, history rewrites, force-push and deletes
(including of `.git` and the project root), and on writes to protected paths; it denies commands that read secret
files (SSH keys, `.env`) outright. The rules live in `shared/agent-guard/policy.json`.

- **Modes.** `mode` is `shadow` (the shipped default: every decision is only logged, nothing is blocked) or
  `enforce` (the guard asks or blocks). Run in shadow for a while, review the log, then switch the mode in your overlay: put `{"mode": "enforce"}` in the overlay's `shared/agent-guard/policy.json`.
- **Turn it off.** `./install.sh --no-guard` leaves the guard out: no Claude Code hook (`~/.claude/settings.json` becomes a generated copy without it), no OpenCode plugin, no `~/bin/agent-guard`, no policy. A guard from an earlier run is removed. `./install.sh --guard` (the default) puts it back.
- **Rollout.** Run `./install.sh` right after pulling the commit that registers the hook: until the policy is
  installed the guard falls back to the repo copy next to `tools/bin/agent-guard` (the log line says
  `"policy": "repo-fallback"`), and a guard failure logs its cause in the `error` field.
- **Log.** Each decision is one JSON line in `~/.local/state/agent-guard/decisions.jsonl`. Review it with
  `jq -r 'select(.decision!="none") | [.decision,.rule,.command] | @tsv' ~/.local/state/agent-guard/decisions.jsonl | sort | uniq -c | sort -rn`.
- **Try a command.** `agent-guard check '<cmd>'` prints the decision for a command without running it.
- **Extra policy keys.** `failClosedTools` lists tools whose commands cannot be parsed safely and are therefore
  always gated; `cloudRules` holds the cloud CLI rules.
- **Known gaps.** The guard reads the command, not what it runs: project scripts and binaries the agent writes
  itself are not inspected; wrappers it does not unwrap hide what they run (`docker exec` and `docker run` are unwrapped); and a bare
  dynamic command name with no sensitive word in it passes.

## Adding things

- A skill: `shared/skills/<name>/SKILL.md`, then `./install.sh`.
- A command or agent: drop a markdown file in `shared/commands/` or `shared/agents/`.
  Frontmatter fields differ between the tools; keep shared files to fields both accept.

Update the vendored skills with `git submodule update --remote vendor/anthropic-skills vendor/cloudflare-security-audit-skill vendor/mattpocock-skills`, then commit
the new pointer and re-run `./install.sh` (it links new skills and prunes removed ones).

## Tests

```bash
bash tests/run.sh
```

Runs the installer against a throwaway `$HOME` with paths containing spaces. Needs `jq`.

## Notes vault

Agent memory and personal notes are Markdown files in one vault, `$NOTES_DIR` (default `~/Notes`),
which is its own git repo synced to a private GitHub repo. The `notes` skill holds the rules.

- `work/` must be git-ignored and is never committed or pushed; `notes-sync` refuses to run (exit 3)
  when it is not ignored, tracked, or staged anyway.
- `INDEX.md` is generated by `notes-index` and lists `work/` notes too, so `notes-sync` keeps it in
  `.git/info/exclude` and refuses to run while it is tracked.
- `notes-sync` scans the staged diff for secrets. On a hit it commits nothing and writes
  `.git/notes-sync.secret-notice` (file:line only), which `notes-hook` shows at session start.
  A false positive is cleared by listing its path in `.git/info/notes-sync-allow`.
- `notes-hook` runs from the session-start, after-write and stop hooks: it pulls, rebuilds the
  index and syncs in the background at most once a minute.

### Sync timer

Hooks sync while a session runs; a timer covers the time between sessions. `notes-sync` exits 0 when
there is nothing to do, so a failed run (offline, conflict, secret) only shows up in the log and in
the notice files the session-start hook prints. Install it by hand on each machine. Run
`notes-sync` once first and check it ends cleanly.

macOS (`launchd`):

```sh
sed "s|@HOME@|$HOME|g" tools/lib/notes-sync.plist.tpl > ~/Library/LaunchAgents/com.ai-setup.notes-sync.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.ai-setup.notes-sync.plist
launchctl kickstart gui/$(id -u)/com.ai-setup.notes-sync   # run now; log: ~/Library/Logs/notes-sync.log
# remove: launchctl bootout gui/$(id -u)/com.ai-setup.notes-sync
```

Linux (`systemd` user timer):

```sh
mkdir -p ~/.config/systemd/user
sed "s|@HOME@|$HOME|g" tools/lib/notes-sync.service.tpl > ~/.config/systemd/user/notes-sync.service
cp tools/lib/notes-sync.timer ~/.config/systemd/user/notes-sync.timer
systemctl --user daemon-reload
systemctl --user enable --now notes-sync.timer
systemctl --user list-timers notes-sync.timer   # log: journalctl --user -u notes-sync
```

### Work notes backup (`work/`)

`work/` is never part of the personal vault. On the work laptop it is its own git repo, backed up to
the company's Bitbucket with `notes-sync --work` (same pull, secret scan, commit and push; it
refuses unless `work/` is its own repo and its remote differs from the personal vault's). One-time
setup, with the company remote URL:

```sh
git -C ~/Notes/work init -b master
git -C ~/Notes/work remote add origin <company bitbucket url>
notes-sync --work   # first run: scan, commit, push
```

Scan hits are listed in `~/Notes/work/.git/info/notes-sync-allow` when they are false positives. Run
it from a timer on the work laptop only: copy `tools/lib/notes-sync-work.service.tpl` (with `@HOME@`
replaced) and `notes-sync-work.timer` to `~/.config/systemd/user/` as `notes-sync-work.*` and enable
the timer like the vault timer above. Do not install it on the Mac, which has no `work/`.

After the first sync on each machine, `git -C ~/Notes status` must be clean and `git -C ~/Notes log -1`
must match on both. `work/` exists only on the work laptop.

## Notes

Checked against the official docs (2026-10-02; OpenCode V2 on 2026-10-16):

- `opencode/opencode.json` uses the OpenCode V2 shape: `mcp.servers.<name>` with `disabled`,
  snake_case OAuth fields, an ordered `permissions` array (last match wins) and `plugins`.
  `opencode debug config` shows how OpenCode reads the installed file.
- OpenCode's global config directory is `~/.config/opencode/`, with plural subdirectory
  names (`agents/`, `commands/`, `skills/`); singular names still work for compatibility.
- OpenCode also loads skills from `~/.claude/skills/`, so skills are linked only there to
  avoid duplicates.
- OpenCode V2 reads only `AGENTS.md`, never `CLAUDE.md`; the installer always provides
  `~/.config/opencode/AGENTS.md`, so Claude-only notes in `claude/CLAUDE.md` stay out of OpenCode.
- Kilo (checked 2026-10-19, Kilo 7.3.46) reads `~/.config/kilo/kilo.json` and expands
  `{env:VAR}` in it, loads `~/.config/kilo/AGENTS.md` as global rules, and reads skills from
  `~/.claude/skills/` itself. It also merges a `kilo.jsonc` from the same folder, so the
  installer backs up an unmanaged `kilo.jsonc` to keep a single source. `kilo debug config` and
  `kilo debug skill` show what it resolved.
- Claude Code resolves `@~/.claude/AGENTS.md` imports from the home directory, which is why
  `claude/CLAUDE.md` uses that path rather than a relative one (it is installed as a symlink).
- In Claude Cowork desktop sessions, a symlinked `~/.claude/CLAUDE.md` is skipped by design.
  Regular Claude Code is unaffected.
