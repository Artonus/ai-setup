test_layout_required_files_exist() {
  local f
  for f in shared/AGENTS.md claude/CLAUDE.md claude/settings.json claude/mcp.json opencode/opencode.json \
           shared/skills/.gitkeep shared/agents/.gitkeep shared/commands/.gitkeep \
           overlay.example/README.md .gitignore; do
    if [ -e "$ROOT/$f" ]; then ok; else fail "missing $f"; fi
  done
}

test_layout_json_configs_are_valid() {
  local f
  for f in claude/settings.json claude/mcp.json opencode/opencode.json \
           overlay.example/claude/settings.json overlay.example/opencode/opencode.json; do
    if jq empty "$ROOT/$f" >/dev/null 2>&1; then ok; else fail "$f is not valid JSON"; fi
  done
}

test_layout_claude_md_imports_shared_agents() {
  assert_contains "$(cat "$ROOT/claude/CLAUDE.md")" "@~/.claude/AGENTS.md" "CLAUDE.md imports AGENTS.md"
}

test_layout_gitignore_covers_private_files() {
  local pat
  for pat in 'overlay/' '*.local.*' 'settings.local.json'; do
    if grep -qxF -- "$pat" "$ROOT/.gitignore"; then ok; else fail ".gitignore missing $pat"; fi
  done
}

test_layout_settings_declare_defaults_and_plugins() {
  local s="$ROOT/claude/settings.json" p
  if jq -e '.tui == "fullscreen"' "$s" >/dev/null; then ok; else fail "tui not set"; fi
  for p in superpowers context7; do
    if jq -e --arg p "$p@claude-plugins-official" '.enabledPlugins[$p] == true' "$s" >/dev/null; then ok; else fail "plugin $p not enabled"; fi
  done
  # Disabled on purpose: duplicates the vendored frontend-design skill.
  if jq -e '.enabledPlugins["frontend-design@claude-plugins-official"] == false' "$s" >/dev/null; then ok; else fail "plugin frontend-design not disabled"; fi
}

test_layout_settings_register_notes_hooks() {
  local s="$ROOT/claude/settings.json"
  if jq -e '[.hooks.SessionStart[] | select(.matcher == "^(startup|resume|clear|compact|fork)$") | .hooks[]
      | select(.command == "\"$HOME/bin/notes-hook\" claude session-start" and .timeout == 30 and (has("onFailure") | not))] | length == 1' "$s" >/dev/null; then ok; else fail "notes SessionStart hook missing or wrong"; fi
  if jq -e '[.hooks.PostToolUse[] | select(.matcher == "Write|Edit|MultiEdit|NotebookEdit") | .hooks[]
      | select(.command == "\"$HOME/bin/notes-hook\" claude post-tool" and .timeout == 10 and (has("onFailure") | not))] | length == 1' "$s" >/dev/null; then ok; else fail "notes PostToolUse hook missing or wrong"; fi
  if jq -e '[.hooks.Stop[].hooks[]
      | select(.command == "\"$HOME/bin/notes-hook\" claude stop" and .timeout == 10 and (has("onFailure") | not))] | length == 1' "$s" >/dev/null; then ok; else fail "notes Stop hook missing or wrong"; fi
  if jq -e '[.hooks.PreToolUse[].hooks[] | select(.command == "\"$HOME/bin/agent-guard\" claude" and .onFailure == "block")] | length == 1' "$s" >/dev/null; then ok; else fail "guard PreToolUse hook lost"; fi
  if jq -e '[.hooks.SessionStart[].hooks[] | select(.command | contains("herdr-agent-state.sh"))] | length == 1' "$s" >/dev/null; then ok; else fail "herdr SessionStart hook lost"; fi
}

test_layout_settings_allow_notes_directory() {
  if jq -e '.permissions.additionalDirectories | index("~/Notes") != null' "$ROOT/claude/settings.json" >/dev/null; then ok; else fail "~/Notes not in additionalDirectories"; fi
}

test_layout_settings_deny_dangerous_commands() {
  local s="$ROOT/claude/settings.json" r
  for r in 'Read(**/.env)' 'Read(**/.env.*)' 'Bash(git push --force:*)' 'Bash(git push -f:*)' \
           'Bash(git reset --hard:*)' 'Bash(rm -rf:*)' 'Bash(sudo:*)' 'Read(~/.ssh/**)' 'Read(~/.aws/**)' \
           'Bash(git diff --output:*)' 'Bash(git log --output:*)' 'Bash(git show --output:*)' \
           'Bash(git switch -f:*)' 'Bash(git switch --discard-changes:*)' \
           'Bash(rm -fr:*)' 'Bash(rm -r -f:*)' 'Bash(rm --recursive --force:*)' 'Bash(git push --force-with-lease:*)' \
           'Bash(git commit -a:*)' 'Bash(git commit --amend:*)' 'Bash(git commit --no-verify:*)'; do
    if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$s" >/dev/null; then ok; else fail "deny missing $r"; fi
  done
  if jq -e '.permissions.deny | (unique | length) == length' "$s" >/dev/null; then ok; else fail "deny has duplicates"; fi
}

test_layout_settings_allow_routine_commands() {
  local s="$ROOT/claude/settings.json" r
  for r in 'Bash(git status:*)' 'Bash(git diff:*)' 'Bash(git log:*)' 'Bash(git add:*)' 'Bash(git commit:*)' \
           'Bash(gh pr view:*)' 'Bash(npm test:*)' 'Bash(pytest:*)' 'Bash(bash tests/run.sh:*)'; do
    if jq -e --arg r "$r" '.permissions.allow | index($r) != null' "$s" >/dev/null; then ok; else fail "allow missing $r"; fi
  done
}

test_layout_settings_keep_outward_actions_prompting() {
  local s="$ROOT/claude/settings.json"
  if jq -e '[.permissions.allow[] | select(test("^Bash\\((git push|gh pr create|npm install|pnpm install|pip install)"))] | length == 0' "$s" >/dev/null; then ok; else fail "an outward-facing command is allowed"; fi
  if jq -e '(.permissions.allow - .permissions.deny) == .permissions.allow' "$s" >/dev/null; then ok; else fail "a rule is in both allow and deny"; fi
}

test_layout_agents_md_keeps_original_and_new_rules() {
  local a
  a="$(cat "$ROOT/shared/AGENTS.md")"
  assert_contains "$a" "Ask before destructive" "original rule: ask before destructive actions"
  assert_contains "$a" "Match the style" "original rule: match style"
  assert_contains "$a" "Never write secrets" "original rule: no secrets"
  assert_contains "$a" "Run the project's tests before claiming" "rule: run tests"
  assert_contains "$a" "Commit only when asked" "rule: commit only when asked"
  assert_contains "$a" "conventional commits" "rule: conventional commits"
  assert_contains "$a" "unless the repo's recent history or its own CLAUDE.md" "rule: commit style defers to the repo"
  assert_contains "$a" "Prefer editing existing files" "rule: prefer editing"
  assert_contains "$a" "Do not add dependencies without saying so" "rule: dependencies"
}

test_layout_commit_command_has_only_description_frontmatter() {
  local f="$ROOT/shared/commands/commit.md" keys
  if [ -f "$f" ]; then ok; else fail "missing shared/commands/commit.md"; return; fi
  assert_eq "---" "$(sed -n 1p "$f")" "frontmatter opens on line 1"
  keys="$(awk 'NR==1{next} /^---$/{exit} {print}' "$f" | sed 's/:.*//' | sort -u | tr '\n' ' ')"
  assert_eq "description " "$keys" "frontmatter has only description"
  assert_contains "$(cat "$f")" "conventional" "commit command defaults to conventional commits"
}

test_layout_settings_allow_nothing_that_bypasses_read_denies_or_destroys_work() {
  local s="$ROOT/claude/settings.json" r
  for r in 'Bash(ruff:*)' 'Bash(cat:*)' 'Bash(grep:*)' 'Bash(rg:*)' 'Bash(git checkout:*)' 'Bash(git stash:*)' 'Bash(git branch:*)'; do
    if jq -e --arg r "$r" '.permissions.allow | index($r) == null' "$s" >/dev/null; then ok; else fail "allow must not contain $r"; fi
  done
}

test_layout_opencode_declares_context7_without_a_literal_key() {
  local o="$ROOT/opencode/opencode.json"
  if jq -e '.mcp.servers.context7.type == "remote" and .mcp.servers.context7.url == "https://mcp.context7.com/mcp" and .mcp.servers.context7.disabled == false' "$o" >/dev/null; then ok; else fail "context7 MCP not declared"; fi
  if jq -e '.mcp.servers.context7.headers.CONTEXT7_API_KEY == "{env:CONTEXT7_API_KEY}"' "$o" >/dev/null; then ok; else fail "context7 key must come from {env:CONTEXT7_API_KEY}"; fi
}

test_layout_agents_md_has_context7_guidance() {
  local a
  a="$(cat "$ROOT/shared/AGENTS.md")"
  assert_contains "$a" "Context7" "AGENTS.md mentions Context7"
  assert_contains "$a" "resolve-library-id" "AGENTS.md names the resolve step"
  assert_contains "$a" "query-docs" "AGENTS.md names the query step"
}

test_layout_todoist_mcp_is_not_declared() {
  if jq -e '.mcp.servers | has("todoist")' "$ROOT/opencode/opencode.json" >/dev/null; then fail "todoist MCP still declared in opencode.json"; else ok; fi
  if jq -e '.mcp | has("todoist")' "$ROOT/kilo/kilo.json" >/dev/null; then fail "todoist MCP still declared in kilo.json"; else ok; fi
}

test_layout_linear_mcp_uses_oauth_in_every_tool() {
  local u="https://mcp.linear.app/mcp"
  if jq -e --arg u "$u" '.mcp.servers.linear.type == "remote" and .mcp.servers.linear.url == $u and .mcp.servers.linear.disabled == false and (.mcp.servers.linear | has("headers") | not)' "$ROOT/opencode/opencode.json" >/dev/null; then ok; else fail "linear MCP not declared in opencode.json"; fi
  if jq -e --arg u "$u" '.mcp.linear.type == "remote" and .mcp.linear.url == $u and .mcp.linear.enabled == true' "$ROOT/kilo/kilo.json" >/dev/null; then ok; else fail "linear MCP not declared in kilo.json"; fi
  if jq -e --arg u "$u" '.mcpServers.linear.type == "http" and .mcpServers.linear.url == $u' "$ROOT/claude/mcp.json" >/dev/null; then ok; else fail "linear MCP not declared in claude/mcp.json"; fi
}

test_layout_base_rules_track_in_linear_and_keep_jira_out() {
  local a
  a="$(cat "$ROOT/shared/AGENTS.md")"
  assert_contains "$a" "Linear" "AGENTS.md names Linear as the tracker"
  assert_contains "$a" "work-tracker" "AGENTS.md points work repos at the overlay skill"
  if grep -rqi "jira" "$ROOT/shared" "$ROOT/claude" "$ROOT/opencode" "$ROOT/kilo" "$ROOT/overlay.example" 2>/dev/null; then fail "Jira must live only in the work overlay"; else ok; fi
}

test_layout_opencode_google_calendar_is_off_until_credentials_exist() {
  local o="$ROOT/opencode/opencode.json"
  if jq -e '.mcp.servers["google-calendar"].type == "remote" and .mcp.servers["google-calendar"].url == "https://calendarmcp.googleapis.com/mcp/v1"' "$o" >/dev/null; then ok; else fail "google-calendar MCP not declared"; fi
  if jq -e '.mcp.servers["google-calendar"].disabled == true' "$o" >/dev/null; then ok; else fail "google-calendar must default to disabled"; fi
  if jq -e '.mcp.servers["google-calendar"].oauth.client_id == "{env:GOOGLE_MCP_CLIENT_ID}" and .mcp.servers["google-calendar"].oauth.client_secret == "{env:GOOGLE_MCP_CLIENT_SECRET}"' "$o" >/dev/null; then ok; else fail "google-calendar OAuth credentials must be {env:} references"; fi
  if jq -e '.mcp.servers["google-calendar"].oauth.scope | test("calendar.events.readonly")' "$o" >/dev/null; then ok; else fail "google-calendar scopes missing"; fi
}

test_layout_opencode_mcp_credentials_are_env_references() {
  local o="$ROOT/opencode/opencode.json"
  if jq -e '[.mcp.servers[] | ((.headers // {}) | to_entries[].value), ((.oauth // {}) | objects | (.client_id, .client_secret) | select(. != null))] | all(test("^(Bearer |Basic )?\\{env:[A-Z0-9_]+\\}$"))' "$o" >/dev/null; then ok; else fail "an MCP header or OAuth credential is not an {env:VAR} reference"; fi
}

test_layout_secrets_md_documents_every_env_reference() {
  local f="$ROOT/SECRETS.md" v vars
  if [ -f "$f" ]; then ok; else fail "missing SECRETS.md"; return; fi
  vars="$(grep -o '{env:[A-Za-z0-9_]*}' "$ROOT/opencode/opencode.json" | sed 's/{env:\(.*\)}/\1/' | sort -u)"
  for v in $vars; do
    if grep -q "\`$v\`" "$f"; then ok; else fail "SECRETS.md does not document $v"; fi
  done
}

test_layout_secrets_md_contains_no_values() {
  if grep -Eq '(sk-[A-Za-z0-9]{10,}|ctx7sk-|Bearer [A-Za-z0-9._-]{20,})' "$ROOT/SECRETS.md" 2>/dev/null; then fail "SECRETS.md looks like it contains a real key"; else ok; fi
}

test_layout_opencode_installs_superpowers_plugin() {
  local o="$ROOT/opencode/opencode.json"
  if jq -e '.plugins | index("superpowers@git+https://github.com/obra/superpowers.git") != null' "$o" >/dev/null; then ok; else fail "superpowers plugin not declared under .plugins"; fi
}

test_layout_opencode_configs_use_v2_keys_only() {
  local o
  for o in "$ROOT/opencode/opencode.json" "$ROOT/overlay.example/opencode/opencode.json"; do
    if jq -e '(has("permission") or has("plugin") or has("provider") or has("tools") or has("agent") or has("command")) | not' "$o" >/dev/null; then ok; else fail "$o has a V1 top-level key"; fi
    if jq -e '(.mcp // {}) | keys - ["servers"] | length == 0' "$o" >/dev/null; then ok; else fail "$o declares an MCP server outside .mcp.servers"; fi
    if jq -e '[(.mcp.servers // {})[] | has("enabled")] | any | not' "$o" >/dev/null; then ok; else fail "$o uses V1 .enabled instead of .disabled"; fi
  done
}

test_layout_opencode_skill_denies_are_v2_permission_rules() {
  local o="$ROOT/opencode/opencode.json"
  if jq -e '.permissions | type == "array" and all(.action and .resource and (.effect | IN("allow", "ask", "deny")))' "$o" >/dev/null; then ok; else fail "permissions must be an array of {action, resource, effect}"; fi
  if jq -e '[.permissions[] | select(.action == "skill" and .resource == "tdd" and .effect == "deny")] | length == 1' "$o" >/dev/null; then ok; else fail "skill deny rules missing"; fi
}

test_layout_claude_mcp_json_headers_are_env_references() {
  local m="$ROOT/claude/mcp.json"
  if jq -e '[.mcpServers[].headers // {} | to_entries[].value] | all(test("^(Bearer|Basic) \\$\\{[A-Z0-9_]+(:-)?\\}$"))' "$m" >/dev/null; then ok; else fail "claude MCP header is not a \${VAR} reference"; fi
}

test_layout_anthropic_skills_is_a_submodule() {
  if grep -q 'vendor/anthropic-skills' "$ROOT/.gitmodules" 2>/dev/null; then ok; else fail "anthropic skills submodule not declared"; fi
}

test_layout_cloudflare_security_audit_skill_is_a_submodule() {
  if grep -q 'vendor/cloudflare-security-audit-skill' "$ROOT/.gitmodules" 2>/dev/null; then ok; else fail "cloudflare security-audit skill submodule not declared"; fi
}

test_layout_matt_pocock_skills_is_a_submodule() {
  if grep -q 'vendor/mattpocock-skills' "$ROOT/.gitmodules" 2>/dev/null; then ok; else fail "mattpocock skills submodule not declared"; fi
}

test_layout_kilo_config_is_v1_with_superpowers_and_env_credentials() {
  local k="$ROOT/kilo/kilo.json"
  if jq empty "$k" >/dev/null 2>&1; then ok; else fail "kilo/kilo.json is not valid JSON"; return; fi
  if jq -e '.plugin | index("superpowers@git+https://github.com/obra/superpowers.git") != null' "$k" >/dev/null; then ok; else fail "superpowers plugin not declared under .plugin (Kilo uses V1 keys)"; fi
  if jq -e '(has("plugins") or has("permissions") or has("providers")) | not' "$k" >/dev/null; then ok; else fail "kilo/kilo.json has a V2 top-level key"; fi
  if jq -e '[.mcp[] | ((.headers // {}) | to_entries[].value), ((.environment // {}) | to_entries[].value | select(test("KEY|TOKEN|PAT|SECRET"; "i")))] | all(test("^(Bearer |Basic )?\\{env:[A-Z0-9_]+\\}$"))' "$k" >/dev/null; then ok; else fail "a Kilo MCP credential is not an {env:VAR} reference"; fi
}

test_layout_matt_workflow_skills_are_not_switched_off() {
  local s="$ROOT/claude/settings.json" o="$ROOT/opencode/opencode.json" k="$ROOT/kilo/kilo.json" n
  for n in grill-with-docs grill-me handoff improve-codebase-architecture setup-matt-pocock-skills triage; do
    if jq -e --arg n "$n" '(.skillOverrides // {})[$n] != "off"' "$s" >/dev/null; then ok; else fail "claude settings switch off $n"; fi
    if jq -e --arg n "$n" '[.permissions[] | select(.action == "skill" and .resource == $n and .effect == "deny")] | length == 0' "$o" >/dev/null; then ok; else fail "opencode denies $n"; fi
    if jq -e --arg n "$n" '(.permission.skill // {})[$n] != "deny"' "$k" >/dev/null; then ok; else fail "kilo denies $n"; fi
  done
}

test_layout_memory_search_is_gone() {
  if jq -e 'has("memory-search") | not' <(jq '.mcpServers' "$ROOT/claude/mcp.json") >/dev/null; then ok; else fail "claude/mcp.json still has memory-search"; fi
  if jq -e '.mcp.servers | has("memory-search") | not' "$ROOT/opencode/opencode.json" >/dev/null; then ok; else fail "opencode.json still has memory-search"; fi
  if jq -e '.mcp | has("memory-search") | not' "$ROOT/kilo/kilo.json" >/dev/null; then ok; else fail "kilo.json still has memory-search"; fi
  if [ ! -e "$ROOT/tools/bin/memory-search-mcp" ]; then ok; else fail "tools/bin/memory-search-mcp still exists"; fi
}

test_layout_no_literal_memory_host_in_configs() {
  if ! grep -l 'artonus.net' "$ROOT/claude/mcp.json" "$ROOT/opencode/opencode.json" "$ROOT/kilo/kilo.json" >/dev/null 2>&1; then ok; else fail "a config contains the literal homelab hostname"; fi
}

test_layout_meeting_notes_agent_has_shared_frontmatter() {
  local f="$ROOT/shared/agents/meeting-notes.md" keys
  if [ -f "$f" ]; then ok; else fail "missing shared/agents/meeting-notes.md"; return; fi
  assert_eq "---" "$(sed -n 1p "$f")" "frontmatter opens on line 1"
  keys="$(awk 'NR==1{next} /^---$/{exit} {print}' "$f" | sed 's/:.*//' | sort -u | tr '\n' ' ')"
  assert_eq "description name " "$keys" "frontmatter has only name and description (both tools accept them)"
  assert_contains "$(cat "$f")" "name: meeting-notes" "agent name matches the filename"
}

test_layout_notes_keeper_agent_runs_on_haiku_in_both_tools() {
  local s="$ROOT/shared/agents/notes-keeper.md" o="$ROOT/opencode/agents/notes-keeper.md"
  if [ -f "$s" ] && [ -f "$o" ]; then ok; else fail "missing shared or opencode notes-keeper agent"; return; fi
  assert_contains "$(cat "$s")" "model: haiku" "Claude Code copy runs on Haiku"
  # OpenCode reads a bare 'haiku' as a provider name and frontmatter beats opencode.json,
  # so its copy carries a provider/model id instead.
  assert_contains "$(cat "$o")" "model: kilo/anthropic/claude-haiku-5.5" "OpenCode copy runs on Haiku through Kilo"
  assert_eq "$(sed 's#^model: haiku$#model: kilo/anthropic/claude-haiku-5.5#' "$s")" "$(cat "$o")" "OpenCode copy matches the shared agent apart from the model line"
  assert_contains "$(cat "$ROOT/shared/skills/notes/SKILL.md")" "notes-keeper" "notes skill points to the notes-keeper agent"
}

test_layout_meeting_notes_agent_describes_sidecar_labels_and_report() {
  local c; c="$(cat "$ROOT/shared/agents/meeting-notes.md" 2>/dev/null)"
  assert_contains "$c" "meeting-X.json" "agent reads the sidecar next to the transcript"
  assert_contains "$c" "started_at" "agent uses started_at from the sidecar"
  assert_contains "$c" "participants" "agent uses sidecar participants"
  assert_contains "$c" "MEETING_NOTES_DIR" "agent scans the K2 notes directory"
  assert_contains "$c" "Remote N" "agent describes Remote N speaker labels"
  assert_contains "$c" "NOTE_TITLE:" "report ends with a NOTE_TITLE line"
  assert_contains "$c" "NOTE_PATH:" "report ends with a NOTE_PATH line"
  assert_contains "$c" "Proposed tasks" "report keeps the Proposed tasks section"
  assert_contains "$c" "Linear" "agent proposes tasks to Linear"
  assert_contains "$c" "work-tracker" "agent defers to the work-tracker skill when the work overlay is installed"
  if printf '%s' "$c" | grep -qi todoist; then fail "agent still mentions Todoist"; else ok; fi
}

test_layout_meeting_tools_are_executable() {
  local f
  for f in tools/bin/meeting-rec tools/bin/meeting-transcribe tools/lib/merge-tracks.py; do
    if [ -x "$ROOT/$f" ]; then ok; else fail "$f is not executable"; fi
  done
}

test_layout_notes_skill_exists_with_frontmatter() {
  local f="$ROOT/shared/skills/notes/SKILL.md"
  if [ -f "$f" ]; then ok; else fail "missing shared/skills/notes/SKILL.md"; return; fi
  if [ "$(head -1 "$f")" = "---" ]; then ok; else fail "notes skill does not start with frontmatter"; fi
  if grep -q '^name: notes$' "$f"; then ok; else fail "notes skill lacks name: notes"; fi
  if grep -q '^description: ' "$f"; then ok; else fail "notes skill lacks a description line"; fi
}

test_layout_morning_skill_exists_with_rules() {
  local f="$ROOT/shared/skills/morning/SKILL.md" c
  if [ -f "$f" ]; then ok; else fail "missing shared/skills/morning/SKILL.md"; return; fi
  if [ "$(head -1 "$f")" = "---" ]; then ok; else fail "morning skill does not start with frontmatter"; fi
  if grep -q '^name: morning$' "$f"; then ok; else fail "morning skill lacks name: morning"; fi
  if grep -q '^description: ' "$f"; then ok; else fail "morning skill lacks a description line"; fi
  c="$(cat "$f")"
  assert_contains "$c" "## Tasks" "skill names the capture section"
  assert_contains "$c" "## Today" "skill names the output section"
  assert_contains "$c" "work/Daily" "skill keeps work items under work/Daily"
  assert_contains "$c" "at most 5" "skill caps the shortlist"
  assert_contains "$c" "after the user confirms" "skill gates tracker changes on confirmation"
  assert_contains "$c" "notes-keeper" "skill uses the notes-keeper agent for the research step"
  assert_contains "$c" "Never build an HTML page" "skill forbids a web brief"
  assert_contains "$c" "## Carried over from" "skill carries open items into today's note"
  assert_contains "$c" "work-status" "skill hooks the work-status overlay skill"
}

test_layout_agents_md_morning_goes_to_daily_note() {
  local c
  c="$(cat "$ROOT/shared/AGENTS.md")"
  assert_contains "$c" "## Morning brief" "AGENTS.md has the morning brief rule"
  assert_contains "$c" "Never build an HTML or web brief" "AGENTS.md forbids a web brief"
}

test_layout_agents_md_points_to_notes_skill() {
  local f="$ROOT/shared/AGENTS.md"
  if grep -q '`notes` skill' "$f"; then ok; else fail "AGENTS.md does not point to the notes skill"; fi
  if ! grep -qiE 'agent-memory|trilium|search_memory_facts|add_memory' "$f"; then ok; else fail "AGENTS.md still mentions agent-memory or Trilium"; fi
}

test_layout_no_agent_memory_or_trilium_mcp_entries() {
  local n
  for n in agent-memory trilium; do
    if jq -e --arg n "$n" '.mcpServers | has($n) | not' "$ROOT/claude/mcp.json" >/dev/null; then ok; else fail "claude/mcp.json still has $n"; fi
    if jq -e --arg n "$n" '.mcp.servers | has($n) | not' "$ROOT/opencode/opencode.json" >/dev/null; then ok; else fail "opencode.json still has $n"; fi
    if jq -e --arg n "$n" '.mcp | has($n) | not' "$ROOT/kilo/kilo.json" >/dev/null; then ok; else fail "kilo.json still has $n"; fi
  done
}

test_layout_trilium_skill_removed() {
  if [ ! -e "$ROOT/shared/skills/trilium-notes" ]; then ok; else fail "shared/skills/trilium-notes still exists"; fi
  if [ ! -e "$ROOT/tools/bin/agent-memory-smoke" ]; then ok; else fail "tools/bin/agent-memory-smoke still exists"; fi
}
