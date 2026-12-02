# Task 5 report: Claude Code wiring

Built: claude/settings.json gets SessionStart (second entry, matcher ^(startup|resume|clear|compact|fork)$, timeout 30), PostToolUse (Write|Edit|MultiEdit|NotebookEdit, timeout 10), Stop (timeout 10), all running "$HOME/bin/notes-hook" claude <event>, no onFailure; permissions.additionalDirectories ["~/Notes"]. Guard and herdr entries untouched.

Guard: the guard asked ("protected-path ... outside the project") for writes under ~/Notes. No existing allow mechanism existed, so I added a narrow one: policy key `writeAllowed` (["~/Notes/memory","~/Notes/work/memory"]) read only in decide_path (Write/Edit tools) via `_write_allowed` in tools/lib/agent_guard/rules.py, comparing real paths (symlinks cannot escape). Protected/ai-setup checks run first and Bash rules are unchanged. Other vault paths still ask.

Docs: hooks reference confirms `timeout` is a valid command-hook field, in seconds (default 600), SessionStart matchers startup|resume|clear|compact|fork, PostToolUse matches tool name. I could NOT verify from the settings/permissions docs that `~` expands in permissions.additionalDirectories (permissions page documents ~/path only for rule patterns). Used `~/Notes` as specified.

TDD: RED layout: 176 passed, 4 failed (notes hooks x3, additionalDirectories); agent_guard_paths: 1 passed, 3 failed (ask). GREEN: layout 180/0, agent_guard_paths 4/0, full suite 1303 passed, 0 failed.
Tests: test_layout_settings_register_notes_hooks, test_layout_settings_allow_notes_directory, test_agent_guard_paths_allow_vault_writes, test_ag_install_no_guard_keeps_the_notes_hooks (new); two existing `SessionStart | length == 1` assertions in test_agent_guard_install.sh updated to 2.

Files: claude/settings.json, shared/agent-guard/policy.json, tools/lib/agent_guard/rules.py, tests/test_layout.sh, tests/test_agent_guard_paths.sh, tests/test_agent_guard_install.sh.

Concerns: only memory dirs are guard-allowed; writing other vault notes still prompts. additionalDirectories `~` expansion unverified.

## Fix round 1 (guard)

Changed: policy `writeAllowed` is now ["~/Notes"] plus new key `writeAllowedExcept` ["~/Notes/.git", "~/Notes/.obsidian"]. `_write_allowed` (tools/lib/agent_guard/rules.py) now: denies if the path (lexical or real form) is under an except path; skips a root whose real path leaves its lexical parent; requires lexical path under lexical root AND real path under real root. Protected/secret/ai-setup checks still run first.
Tests (tests/test_agent_guard_paths.sh): test_agent_guard_paths_allow_vault_writes (positives incl. spaces), test_agent_guard_paths_vault_exclusions_and_lookalikes_ask (.git, .obsidian, memory/../.git, Notes2, NotesX, Notes/../), test_agent_guard_paths_symlinked_vault_entries_do_not_widen (memory -> outside, -> HOME, -> .git, vault root symlinked out).
RED (new tests, old guard code and policy): `focus.sh <repo> agent_guard_paths` gave 12 passed, 8 failed (symlink cases got none instead of ask; whole-vault paths asked). The .git/.obsidian cases pass trivially against the old code because it never allowed them; they guard the new allow.
GREEN: agent_guard_paths 20/0, layout 180/0, full suite (tests/run.sh, includes ag_install and ag_rules) 1319 passed, 0 failed.

## Fix round 2 (guard)

Changed `_write_allowed`: the writeAllowedExcept check now casefolds the path forms (lexical and real) and the except roots, so `.GIT`, `.Git`, `.Obsidian` ask; a root whose real path equals its real parent no longer counts (vault root -> HOME widened nothing now). Other guard rules untouched.
Tests added to tests/test_agent_guard_paths.sh: casefold cases in the exclusion test; test_agent_guard_paths_casefold_exclusion_does_not_overmatch (.gitignore-notes, gitnotes, obsidian-notes pass); test_agent_guard_paths_vault_root_symlinked_to_home_does_not_widen.
RED (old rules.py, new tests): agent_guard_paths 23 passed, 7 failed. GREEN: 30/0; layout 180/0; full suite (includes ag_rules, ag_install; their names are test_ag_* so the focus prefix does not match them) 1329 passed, 0 failed.
