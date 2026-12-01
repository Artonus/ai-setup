#!/usr/bin/env bash
# Tests for tools/bin/notes-hook. Everything lives under $T; notes-sync and notes-index are stubbed.

nh() { python3 "$ROOT/tools/bin/notes-hook" "$@"; }

# nh_setup: vault $T/vault, state dir in $T, stubs that log their calls to $T/*.log.
nh_setup() {
  export HOME="$T/home" NOTES_DIR="$T/vault" XDG_STATE_HOME="$T/state"
  mkdir -p "$HOME" "$NOTES_DIR/memory"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s/sync.log"\n' "$T" > "$T/sync-stub"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s/index.log"\nprintf "%%s\\n" "- memory/x.md — stub entry" > "%s/vault/INDEX.md"\n' "$T" "$T" > "$T/index-stub"
  chmod +x "$T/sync-stub" "$T/index-stub"
  export NOTES_SYNC_BIN="$T/sync-stub" NOTES_INDEX_BIN="$T/index-stub"
}

nh_lines() { [ -f "$1" ] && wc -l < "$1" | tr -d ' ' || echo 0; }

test_notes_hook_session_start_prints_index_and_rules() {
  nh_setup
  printf 'sync trouble here\n' > "$NOTES_DIR/.sync-notice"
  local out
  out="$(nh session-start)"
  assert_contains "$out" "memory/x.md — stub entry" "index is printed"
  assert_contains "$out" "rg" "rules mention rg"
  assert_contains "$out" "memory/" "rules mention memory/"
  assert_contains "$out" "work/" "rules mention work/"
  assert_contains "$out" "secret" "rules mention secrets"
  assert_contains "$out" "sync trouble here" "sync notice is printed"
  assert_contains "$(cat "$T/sync.log")" "--pull-only" "pull-only sync ran"
}

test_notes_hook_session_start_silent_when_root_missing() {
  nh_setup
  rm -rf "$NOTES_DIR"
  local out rc=0
  out="$(nh session-start)" || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_eq "" "$out" "no output"
}

test_notes_hook_session_start_survives_failing_sync() {
  nh_setup
  printf '#!/usr/bin/env bash\nexit 3\n' > "$T/sync-stub"
  local out rc=0
  out="$(nh session-start)" || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_contains "$out" "stub entry" "index still printed"
}

test_notes_hook_stop_nudges_once_when_files_edited_and_nothing_stored() {
  nh_setup
  nh after-write --session s1 --path "$T/outside.txt"
  local first second
  first="$(nh before-stop --session s1)"
  second="$(nh before-stop --session s1)"
  assert_eq '{"decision":"block","reason":"Store what is worth keeping in memory/ (work facts in work/memory/), or say there is nothing."}' "$first" "first call nudges"
  assert_eq "" "$second" "second call is silent"
}

test_notes_hook_stop_quiet_when_something_was_stored() {
  nh_setup
  nh after-write --session s2 --path "$T/outside.txt"
  nh after-write --session s2 --path "$NOTES_DIR/memory/n.md"
  assert_eq "" "$(nh before-stop --session s2)" "no nudge"
}

test_notes_hook_stop_quiet_when_nothing_edited() {
  nh_setup
  assert_eq "" "$(nh before-stop --session s3)" "no nudge without edits"
}

test_notes_hook_stop_respects_stop_hook_active() {
  nh_setup
  nh after-write --session s4 --path "$T/outside.txt"
  assert_eq "" "$(nh before-stop --session s4 --stop-hook-active)" "silent when active"
  assert_contains "$(nh before-stop --session s4)" "block" "still nudges later when not active"
}

test_notes_hook_after_write_reindexes_only_inside_root() {
  nh_setup
  nh after-write --session s5 --path "$T/outside.txt"
  assert_eq 0 "$(nh_lines "$T/index.log")" "no index for outside edit"
  nh after-write --session s5 --path "$NOTES_DIR/memory/a.md"
  assert_eq 1 "$(nh_lines "$T/index.log")" "index for inside edit"
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do [ -f "$T/sync.log" ] && break; sleep 0.3; done
  assert_eq 1 "$(nh_lines "$T/sync.log")" "one background sync"
  nh after-write --session s5 --path "$NOTES_DIR/memory/b.md"
  sleep 0.5
  assert_eq 2 "$(nh_lines "$T/index.log")" "index again"
  assert_eq 1 "$(nh_lines "$T/sync.log")" "sync throttled within 60 s"
}

test_notes_hook_after_write_resolves_symlinked_root_and_spaces() {
  nh_setup
  mkdir -p "$T/real vault/memory"
  rm -rf "$NOTES_DIR"; ln -s "$T/real vault" "$NOTES_DIR"
  nh after-write --session s6 --path "$T/real vault/memory/a b.md"
  nh after-write --session s6 --path "$NOTES_DIR/memory/c.md"
  assert_eq "" "$(nh before-stop --session s6)" "both edits count as stored"
  assert_eq 2 "$(nh_lines "$T/index.log")" "both edits reindexed"
}

test_notes_hook_claude_session_start_emits_additional_context_json() {
  nh_setup
  local out
  out="$(printf '{"session_id":"abc"}' | nh claude session-start)"
  assert_contains "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.additionalContext')" "stub entry" "additionalContext has index"
  assert_eq SessionStart "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.hookEventName')" "event name"
}

test_notes_hook_claude_post_tool_and_stop_flow() {
  nh_setup
  local out
  out="$(printf '{"session_id":"c1","tool_name":"Edit","tool_input":{"file_path":"%s/x.txt"}}' "$T" | nh claude post-tool)"
  assert_eq "" "$out" "post-tool prints nothing"
  printf '{"session_id":"c1","tool_name":"NotebookEdit","tool_input":{"notebook_path":"%s/n.ipynb"}}' "$T" | nh claude post-tool
  out="$(printf '{"session_id":"c1","stop_hook_active":false}' | nh claude stop)"
  assert_eq block "$(printf '%s' "$out" | jq -r .decision)" "stop blocks"
  out="$(printf '{"session_id":"c1","stop_hook_active":false}' | nh claude stop)"
  assert_eq "" "$out" "only once"
}

test_notes_hook_session_id_is_sanitized_for_state_file() {
  nh_setup
  nh after-write --session '../../evil/id' --path "$T/outside.txt"
  assert_missing "$T/evil"
  assert_eq 1 "$(find "$XDG_STATE_HOME/notes-hook" -name '*.json' | wc -l | tr -d ' ')" "one state file inside the state dir"
}

test_notes_hook_fail_open_on_garbage_stdin() {
  nh_setup
  local sub out rc
  for sub in session-start post-tool stop; do
    rc=0; out="$(printf 'not json at all' | nh claude "$sub")" || rc=$?
    assert_eq 0 "$rc" "$sub exit code on garbage"
    rc=0; out="$(nh claude "$sub" < /dev/null)" || rc=$?
    assert_eq 0 "$rc" "$sub exit code on empty stdin"
    [ "$sub" = session-start ] || assert_eq "" "$out" "$sub silent on empty stdin"
  done
  rc=0; nh bogus-subcommand > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "unknown subcommand exits 0"
}

test_notes_hook_session_start_prints_secret_notice() {
  nh_setup
  mkdir -p "$NOTES_DIR/.git"
  printf 'notes-sync: possible secret at k8s.md:3\n' > "$NOTES_DIR/.git/notes-sync.secret-notice"
  assert_contains "$(nh session-start)" "possible secret at k8s.md:3" "secret notice is printed"
}

test_notes_hook_timeout_kills_whole_group_and_frees_lock() {
  nh_setup
  mkdir -p "$NOTES_DIR/.git"
  cat > "$T/hang-stub" <<STUB
#!/usr/bin/env bash
echo \$\$ > "$T/hang.pid"
mkdir "$NOTES_DIR/.git/notes-sync.lock" || exit 0
trap 'rmdir "$NOTES_DIR/.git/notes-sync.lock" 2> /dev/null' EXIT
out="\$(sh -c 'echo \$\$ > "\$1"; exec sleep 37' _ "$T/sleep.pid")"
STUB
  chmod +x "$T/hang-stub"
  python3 -c 'import sys, importlib.machinery as m; h = m.SourceFileLoader("nh", sys.argv[1]).load_module(); h.run_quiet([sys.argv[2]], 1)' \
    "$ROOT/tools/bin/notes-hook" "$T/hang-stub"
  local p s i
  p="$(cat "$T/hang.pid" 2> /dev/null)"; s="$(cat "$T/sleep.pid" 2> /dev/null)"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$p" 2> /dev/null || kill -0 "$s" 2> /dev/null || [ -d "$NOTES_DIR/.git/notes-sync.lock" ] || break
    sleep 0.3
  done
  [ -n "$p" ] && [ -n "$s" ] && ok || fail "stub did not record its pids"
  if kill -0 "$p" 2> /dev/null || kill -0 "$s" 2> /dev/null; then
    fail "a process of the sync group survived"; kill -9 "$p" "$s" 2> /dev/null
  else ok; fi
  assert_missing "$NOTES_DIR/.git/notes-sync.lock"
}

test_notes_hook_new_env_clears_vault_and_git_variables() {
  local outer="$T" v leaked=""
  export NOTES_DIR=x NOTES_SYNC_BIN=x NOTES_INDEX_BIN=x GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t
  new_env
  rm -rf "$T"; T="$outer"
  for v in NOTES_DIR NOTES_SYNC_BIN NOTES_INDEX_BIN GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM \
    GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL; do
    [ -n "${!v+x}" ] && leaked="$leaked $v"
  done
  assert_eq "" "$leaked" "new_env leaves no test variable set"
}
