#!/usr/bin/env bash
# Tests for tools/bin/meeting-notes-run and meeting-notify, with fake agent and desktop tools.
# Helpers are prefixed _n_ so run.sh does not take them for tests.

_n_RUN="$ROOT/tools/bin/meeting-notes-run"
_n_NOTIFY="$ROOT/tools/bin/meeting-notify"

_n_setup() {
  N_DIR="$T/notes"
  N_VAULT="$T/vault"
  N_BIN="$T/bin"
  N_CALLS="$T/agent.calls"
  mkdir -p "$N_DIR" "$N_BIN" "$N_VAULT"
  : > "$N_CALLS"
  printf 'Me: hello\nRemote 1: hi\n' > "$N_DIR/meeting-2026-01-01-1000.txt"
  N_TR="$N_DIR/meeting-2026-01-01-1000.txt"
  # fake agent: logs the call, prints a report; behaviour switched by files in $T
  cat > "$N_BIN/agent" <<EOS
#!/usr/bin/env bash
echo "called \$MEETING_NOTES_FILE" >> "$N_CALLS"
echo "vault-seen \$NOTES_DIR" >> "$T/agent.env"
[ -f "$T/agent-sleep" ] && sleep "\$(cat "$T/agent-sleep")"
if [ -f "$T/agent-fail" ]; then echo "boom" >&2; exit 7; fi
echo "# Report"
echo "Proposed tasks: none"
echo "NOTE_TITLE: Standup 2026-01-01"
mkdir -p "$N_VAULT/work/Meetings"
printf -- '---\\ndescription: d\\ntags: [meeting]\\nupdated: 2026-01-01\\ntranscript: meeting-2026-01-01-1000.txt\\n---\\n' > "$N_VAULT/work/Meetings/2026-01-01 Standup.md"
[ -f "$T/agent-noid" ] || echo "NOTE_PATH: $N_VAULT/work/Meetings/2026-01-01 Standup.md"
EOS
  chmod +x "$N_BIN/agent"
}

# _n_run [transcript]: run meeting-notes-run with the fake agent; sets N_OUT and N_RC.
_n_run() {
  N_OUT="$(PATH="$N_BIN:$PATH" MEETING_NOTES_DIR="$N_DIR" MEETING_NOTES_CMD="$N_BIN/agent" \
    MEETING_NOTES_TIMEOUT="${N_TIMEOUT:-20}" TMPDIR="$T" \
    NOTES_DIR="${N_VAULT_DIR-$N_VAULT}" \
    "$_n_RUN" "${1:-$N_TR}" 2>&1)"
  N_RC=$?
}

test_notes_run_success() {
  _n_setup
  _n_run
  assert_eq 0 "$N_RC" "success exit code"
  [ -f "$N_DIR/meeting-2026-01-01-1000.notes-done" ] && ok || fail "marker missing"
  assert_contains "$(cat "$N_DIR/meeting-2026-01-01-1000.report.md")" "NOTE_PATH: $N_VAULT/work/Meetings/2026-01-01 Standup.md" "report content"
  [ -f "$N_VAULT/work/Meetings/2026-01-01 Standup.md" ] && ok || fail "note file missing in vault"
  assert_contains "$(cat "$N_VAULT/work/Meetings/2026-01-01 Standup.md")" "transcript: meeting-2026-01-01-1000.txt" "frontmatter names the transcript"
  assert_eq 1 "$(wc -l < "$N_CALLS" | tr -d ' ')" "agent called once"
  assert_contains "$(cat "$N_DIR/.notes.log")" "done" "log has done"
}

test_notes_run_prompt_forbids_task_creation() {
  _n_setup
  cat > "$N_BIN/agent" <<EOS
#!/usr/bin/env bash
echo "\$MEETING_NOTES_PROMPT" > "$T/prompt"
echo "NOTE_TITLE: t"
EOS
  _n_run
  assert_contains "$(cat "$T/prompt")" "Do NOT create any tasks" "prompt forbids creating tasks"
  assert_contains "$(cat "$T/prompt")" "Proposed tasks" "prompt names the Proposed tasks section"
  assert_contains "$(cat "$T/prompt")" "$N_TR" "prompt names the file"
}

test_notes_run_rerun_is_noop() {
  _n_setup
  _n_run
  _n_run
  assert_eq 0 "$N_RC" "rerun exit code"
  assert_eq 1 "$(wc -l < "$N_CALLS" | tr -d ' ')" "agent not called a second time"
  assert_contains "$(cat "$N_DIR/.notes.log")" "already done" "log notes skip"
}

test_notes_run_agent_failure() {
  _n_setup
  : > "$T/agent-fail"
  _n_run
  assert_eq 1 "$N_RC" "failure exit code"
  [ -e "$N_DIR/meeting-2026-01-01-1000.notes-done" ] && fail "marker must not exist" || ok
  [ -e "$N_DIR/meeting-2026-01-01-1000.report.md" ] && fail "report must not exist" || ok
  assert_contains "$(cat "$N_DIR/.notes.log")" "exit code 7" "log has exit code"
  assert_contains "$(cat "$N_DIR/.notes.log")" "boom" "log has stderr tail"
  # a retry after the failure is possible
  rm "$T/agent-fail"
  _n_run
  assert_eq 0 "$N_RC" "retry succeeds"
}

test_notes_run_timeout() {
  _n_setup
  echo 30 > "$T/agent-sleep"
  N_TIMEOUT=1 _n_run
  assert_eq 1 "$N_RC" "timeout exit code"
  assert_contains "$(cat "$N_DIR/.notes.log")" "timed out" "log has timeout"
  [ -e "$N_DIR/meeting-2026-01-01-1000.notes-done" ] && fail "marker must not exist" || ok
}

test_notes_run_parallel_lock() {
  _n_setup
  echo 2 > "$T/agent-sleep"
  _n_run >/dev/null &
  local bg=$!
  local i=0
  while [ ! -s "$N_CALLS" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
  _n_run
  assert_eq 3 "$N_RC" "second run is locked out"
  wait "$bg"
  assert_eq 1 "$(wc -l < "$N_CALLS" | tr -d ' ')" "agent called once"
  [ -f "$N_DIR/meeting-2026-01-01-1000.notes-done" ] && ok || fail "first run finished"
}

test_notes_run_missing_vault() {
  _n_setup
  N_VAULT_DIR="$T/no-such-vault" _n_run
  assert_eq 2 "$N_RC" "missing vault exit code"
  assert_contains "$N_OUT" "NOTES_DIR" "names NOTES_DIR"
  assert_eq 0 "$(wc -l < "$N_CALLS" | tr -d ' ')" "agent not called"
  case "$N_OUT" in *TRILIUM*) fail "no Trilium mention expected" ;; *) ok ;; esac
}

test_notes_run_prompt_targets_vault_and_transcript_check() {
  _n_setup
  cat > "$N_BIN/agent" <<EOS
#!/usr/bin/env bash
echo "\$MEETING_NOTES_PROMPT" > "$T/prompt"
echo "NOTE_TITLE: t"
EOS
  _n_run
  assert_contains "$(cat "$T/prompt")" "NOTE_PATH:" "prompt asks for NOTE_PATH"
  assert_contains "$(cat "$T/prompt")" "$N_VAULT/work/Meetings" "prompt names the meetings folder"
  case "$(cat "$T/prompt")" in *NOTE_ID*|*Trilium*) fail "stale Trilium wording" ;; *) ok ;; esac
}

test_notes_run_agent_gets_vault_access_in_default_command() {
  _n_setup
  mkdir -p "$T/fakebin"
  printf '#!/usr/bin/env bash\npwd -P > "%s"\nfor a in "$@"; do printf "%%s\\n" "$a"; done > "%s"\necho "NOTE_TITLE: t"\n' "$T/claude.pwd" "$T/claude.args" > "$T/fakebin/claude"
  chmod +x "$T/fakebin/claude"
  N_OUT="$(PATH="$T/fakebin:$PATH" MEETING_NOTES_DIR="$N_DIR" MEETING_NOTES_TIMEOUT=20 TMPDIR="$T" \
    NOTES_DIR="$N_VAULT" "$_n_RUN" "$N_TR" 2>&1)"; N_RC=$?
  assert_eq 0 "$N_RC" "default command runs"
  local args vault; args="$(cat "$T/claude.args")"; vault="$(cd "$N_VAULT" && pwd -P)"
  assert_eq "$vault" "$(cat "$T/claude.pwd")" "claude starts in the vault root"
  assert_contains "$args" "$vault" "vault added as directory"
  assert_contains "$args" "Write(/$vault/work/Meetings/**)" "Write scoped to work/Meetings"
  assert_contains "$args" "Edit(/$vault/work/Meetings/**)" "Edit scoped to work/Meetings"
  case "$args" in *$'\nWrite\n'*|*$'\nEdit\n'*) fail "Write/Edit must not be unscoped" ;; *) ok ;; esac
  assert_contains "$args" "Read" "read allowed"
  case "$args" in *bypass*|*dangerously*|*Bash*) fail "no bypass mode and no Bash" ;; *) ok ;; esac
}

test_notes_run_skips_transcript_already_in_vault() {
  _n_setup
  mkdir -p "$N_VAULT/work/Meetings"
  printf -- '---\ndescription: d\ntags: [meeting]\nupdated: 2026-01-01\ntranscript: meeting-2026-01-01-1000.txt\n---\n' > "$N_VAULT/work/Meetings/2026-01-01 Standup.md"
  cat > "$N_BIN/agent" <<EOS
#!/usr/bin/env bash
echo "\$MEETING_NOTES_PROMPT" > "$T/prompt"
echo "NOTE_TITLE: t"
EOS
  _n_run
  # the agent decides "already processed"; the prompt must tell it where and how to check
  assert_contains "$(cat "$T/prompt")" "transcript: meeting-2026-01-01-1000.txt" "prompt carries the transcript: check"
  assert_contains "$(cat "$T/prompt")" "already" "prompt covers already-processed transcripts"
  assert_contains "$(cat "$T/prompt")" "no pair" "prompt: no NOTE lines when skipped"
  assert_contains "$(cat "$ROOT/shared/agents/meeting-notes.md")" 'Grep tool with a literal (fixed-string) match for `transcript: <filename>`' "agent uses a literal Grep match"
  # the runner reports a skipped transcript without a NOTE_PATH line and does not fail
  assert_eq 0 "$N_RC" "skip run succeeds"
  grep -q '^NOTE_PATH:' "$N_DIR/meeting-2026-01-01-1000.report.md" && fail "skipped transcript must have no NOTE_PATH" || ok
}

test_notes_run_usage() {
  _n_setup
  _n_run "$N_DIR/nope.txt"
  assert_eq 2 "$N_RC" "missing transcript"
}

test_notes_run_report_without_note_id() {
  _n_setup
  : > "$T/agent-noid"
  _n_run
  assert_eq 0 "$N_RC" "still success"
  assert_contains "$(cat "$N_DIR/.notes.log")" "no NOTE_PATH" "warns in log"
  # notify then sends a notification without link
  : > "$T/ns.calls"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\n' "$T/ns.calls" > "$N_BIN/notify-send"
  chmod +x "$N_BIN/notify-send"
  PATH="$N_BIN:$PATH" "$_n_NOTIFY" "$N_DIR/meeting-2026-01-01-1000.report.md"
  assert_contains "$(cat "$T/ns.calls")" "Notatka gotowa" "notification sent"
  assert_contains "$(cat "$T/ns.calls")" "Standup 2026-01-01" "title in body"
  case "$(cat "$T/ns.calls")" in *"http://"*) fail "no link expected" ;; *) ok ;; esac
}

_n_notify_fakes() {
  mkdir -p "$N_BIN"
  : > "$T/ns.calls"; : > "$T/xo.calls"
  # $1 = "action" makes the fake notify-send advertise --action and answer "open"
  cat > "$N_BIN/notify-send" <<EOS
#!/usr/bin/env bash
case "\$1" in --help) echo "  -A, --action=[NAME=]Text"; exit 0 ;; esac
echo "\$*" >> "$T/ns.calls"
$( [ "${1:-}" = action ] && echo 'echo open' )
EOS
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\n' "$T/xo.calls" > "$N_BIN/xdg-open"
  chmod +x "$N_BIN/notify-send" "$N_BIN/xdg-open"
  printf 'x\nNOTE_TITLE: Planning\nNOTE_PATH: /v/work/Meetings/2026-01-01 Planning.md\n' > "$T/r.report.md"
}

test_notify_names_file_and_opens_it() {
  _n_setup
  _n_notify_fakes action
  PATH="$N_BIN:$PATH" MEETING_NOTIFY_SYNC=1 "$_n_NOTIFY" "$T/r.report.md"
  assert_contains "$(cat "$T/ns.calls")" "2026-01-01 Planning.md" "file name in body"
  assert_contains "$(cat "$T/ns.calls")" "--action" "action passed"
  assert_contains "$(cat "$T/xo.calls")" "/v/work/Meetings/2026-01-01 Planning.md" "xdg-open opens the file"
}

test_notify_without_action_support() {
  _n_setup
  _n_notify_fakes
  PATH="$N_BIN:$PATH" MEETING_NOTIFY_SYNC=1 "$_n_NOTIFY" "$T/r.report.md"
  assert_contains "$(cat "$T/ns.calls")" "2026-01-01 Planning.md" "file name in body"
  assert_eq "" "$(cat "$T/xo.calls")" "xdg-open not called"
}

test_notify_without_note_path_or_notify_send() {
  _n_setup
  _n_notify_fakes
  printf 'x\nNOTE_TITLE: Planning\n' > "$T/r.report.md"
  PATH="$N_BIN:$PATH" "$_n_NOTIFY" "$T/r.report.md"
  case "$(cat "$T/ns.calls")" in *".md"*) fail "no file expected" ;; *) ok ;; esac
  assert_contains "$(cat "$T/ns.calls")" "Planning" "title only"
  # no notify-send at all: silent, exit 0 (restricted PATH keeps the real one out)
  rm "$N_BIN/notify-send"
  local out rc
  out="$(PATH="$N_BIN:/usr/bin:/bin" "$_n_NOTIFY" "$T/r.report.md" 2>&1)"; rc=$?
  assert_eq 0 "$rc" "silent skip exit code"
  assert_eq "" "$out" "no output"
}
