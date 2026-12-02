#!/usr/bin/env bash
# Tests for tools/bin/notes-sync. Remotes are local bare repos under $T; no network, no ssh.

ns() { bash "$ROOT/tools/bin/notes-sync" "$@"; }

ns_git_env() {
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
}

# ns_setup: bare remote $T/remote.git, clones $T/a and $T/b, with a pushed first commit.
ns_setup() {
  ns_git_env
  git init -q --bare -b main "$T/remote.git"
  git clone -q "$T/remote.git" "$T/a" 2> /dev/null
  git -C "$T/a" checkout -q -b main 2> /dev/null
  printf 'work/\n' > "$T/a/.gitignore"
  printf 'line one\nline two\n' > "$T/a/shared.md"
  git -C "$T/a" add -A
  git -C "$T/a" commit -q -m init
  git -C "$T/a" push -q -u origin main 2> /dev/null
  git clone -q "$T/remote.git" "$T/b" 2> /dev/null
}

ns_remote_count() { git -C "$T/remote.git" log --format=%s main | grep -c '^sync$'; }

test_notes_sync_commits_and_pushes_changes() {
  ns_setup
  printf 'hello\n' > "$T/a/new.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_eq 1 "$(ns_remote_count)" "remote has one sync commit"
  assert_eq "" "$(git -C "$T/a" status --porcelain)" "tree is clean"
}

test_notes_sync_noop_when_clean() {
  ns_setup
  local before after rc=0
  before="$(git -C "$T/a" rev-parse HEAD)"
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  after="$(git -C "$T/a" rev-parse HEAD)"
  assert_eq 0 "$rc" "exit code"
  assert_eq "$before" "$after" "no new commit"
}

test_notes_sync_blocks_secret_without_leaking_value() {
  ns_setup
  local before out rc=0
  before="$(git -C "$T/a" rev-parse HEAD)"
  printf 'fine\ntoken = abcdefgh12345678\n' > "$T/a/creds.md"
  out="$(ns --root "$T/a" 2>&1)" || rc=$?
  assert_eq 1 "$rc" "exit code"
  assert_eq "$before" "$(git -C "$T/a" rev-parse HEAD)" "nothing committed"
  assert_eq "" "$(git -C "$T/a" diff --cached --name-only)" "index is unstaged"
  assert_contains "$out" "creds.md:2" "file and line are named"
  case $out in *abcdefgh12345678*) fail "output leaks the secret value" ;; *) ok ;; esac
}

test_notes_sync_conflict_aborts_cleanly() {
  ns_setup
  printf 'line one\nremote change\n' > "$T/a/shared.md"
  ns --root "$T/a" > /dev/null 2>&1
  printf 'line one\nlocal change\n' > "$T/b/shared.md"
  git -C "$T/b" add -A
  git -C "$T/b" commit -q -m local
  local rc=0
  ns --root "$T/b" > /dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "exit code"
  [ -f "$T/b/.sync-notice" ] && ok || fail ".sync-notice missing"
  [ -d "$T/b/.git/rebase-merge" ] || [ -d "$T/b/.git/rebase-apply" ] && fail "rebase still in progress" || ok
  assert_contains "$(cat "$T/b/shared.md")" "local change" "local edit intact"
  assert_eq "" "$(git -C "$T/b" status --porcelain | grep -v '^??')" "no conflicted or modified files"
}

test_notes_sync_autostash_conflict_keeps_local_edit_in_stash() {
  ns_setup
  printf 'line one\nremote change\n' > "$T/a/shared.md"
  ns --root "$T/a" > /dev/null 2>&1
  printf 'line one\nlocal change\n' > "$T/b/shared.md"
  local rc=0
  ns --root "$T/b" > /dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "exit code"
  [ -f "$T/b/.sync-notice" ] && ok || fail ".sync-notice missing"
  assert_contains "$(git -C "$T/b" stash show -p 2> /dev/null)" "local change" "edit is kept in the stash"
  assert_eq "" "$(git -C "$T/b" diff --name-only --diff-filter=U)" "no unmerged files"
}

test_notes_sync_refuses_when_work_not_ignored() {
  ns_setup
  local before rc=0
  : > "$T/a/.gitignore"
  git -C "$T/a" add -A
  git -C "$T/a" commit -q -m noignore
  before="$(git -C "$T/a" rev-parse HEAD)"
  printf 'x\n' > "$T/a/new.md"
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_eq "$before" "$(git -C "$T/a" rev-parse HEAD)" "nothing committed"
  assert_eq "" "$(git -C "$T/a" diff --cached --name-only)" "nothing staged"
}

test_notes_sync_never_publishes_work_directory() {
  ns_setup
  mkdir -p "$T/a/work"
  printf 'private\n' > "$T/a/work/x.md"
  printf 'public\n' > "$T/a/pub.md"
  ns --root "$T/a" > /dev/null 2>&1
  local files
  files="$(git -C "$T/remote.git" ls-tree -r --name-only main)"
  assert_contains "$files" "pub.md" "public note is pushed"
  case $files in *work*) fail "work/ reached the remote" ;; *) ok ;; esac
}

test_notes_sync_handles_spaces_and_polish_names() {
  ns_setup
  mkdir -p "$T/a/Zażółć gęślą"
  printf 'x\n' > "$T/a/Zażółć gęślą/jaźń notatka.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_eq 1 "$(ns_remote_count)" "synced"
  assert_contains "$(git -C "$T/remote.git" ls-tree -r --name-only -z main | tr '\0' '\n')" "jaźń notatka.md" "file is on the remote"
}

test_notes_sync_pull_only_leaves_local_changes_uncommitted() {
  ns_setup
  printf 'remote file\n' > "$T/a/fromA.md"
  ns --root "$T/a" > /dev/null 2>&1
  printf 'local only\n' > "$T/b/local.md"
  local rc=0
  ns --root "$T/b" --pull-only > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  [ -f "$T/b/fromA.md" ] && ok || fail "pull did not bring remote file"
  assert_eq "?? local.md" "$(git -C "$T/b" status --porcelain)" "local change stays uncommitted"
  assert_eq 1 "$(ns_remote_count)" "no extra commit on remote"
}

test_notes_sync_without_remote_commits_locally() {
  ns_git_env
  mkdir "$T/solo"
  git -C "$T/solo" init -q
  printf 'work/\n' > "$T/solo/.gitignore"
  printf 'a\n' > "$T/solo/a.md"
  local rc=0
  ns --root "$T/solo" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_eq "sync" "$(git -C "$T/solo" log -1 --format=%s)" "committed locally"
}

test_notes_sync_stale_lock_is_ignored_fresh_lock_skips() {
  ns_setup
  printf 'x\n' > "$T/a/new.md"
  mkdir "$T/a/.git/notes-sync.lock"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "fresh lock: exit code"
  assert_eq 0 "$(ns_remote_count)" "fresh lock: no work done"
  touch -t 202001010000 "$T/a/.git/notes-sync.lock"
  rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "stale lock: exit code"
  assert_eq 1 "$(ns_remote_count)" "stale lock: work done"
  [ -d "$T/a/.git/notes-sync.lock" ] && fail "lock left behind" || ok
}

# ns_diverge: a pushes a change to shared.md; b has a conflicting local commit (not yet synced).
ns_diverge() {
  ns_setup
  printf 'line one\nremote change\n' > "$T/a/shared.md"
  ns --root "$T/a" > /dev/null 2>&1
  printf 'line one\nlocal change\n' > "$T/b/shared.md"
  git -C "$T/b" add -A
  git -C "$T/b" commit -q -m local
}

test_notes_sync_leaves_unfinished_manual_merge_alone() {
  ns_diverge
  git -C "$T/b" pull -q --no-rebase > /dev/null 2>&1
  printf 'line one\nmy resolution\n' > "$T/b/shared.md"
  local rc=0
  ns --root "$T/b" > /dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "exit code"
  [ -f "$T/b/.git/MERGE_HEAD" ] && ok || fail "MERGE_HEAD was removed"
  assert_contains "$(cat "$T/b/shared.md")" "my resolution" "resolution intact"
  [ -f "$T/b/.sync-notice" ] && ok || fail ".sync-notice missing"
  assert_eq 1 "$(ns_remote_count)" "nothing pushed beyond a's sync"
}

test_notes_sync_leaves_manual_rebase_alone() {
  ns_diverge
  git -C "$T/b" pull -q --rebase > /dev/null 2>&1
  local before rc=0
  before="$(git -C "$T/b" rev-parse HEAD)"
  ns --root "$T/b" > /dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "exit code"
  { [ -d "$T/b/.git/rebase-merge" ] || [ -d "$T/b/.git/rebase-apply" ]; } && ok || fail "manual rebase was aborted"
  assert_eq "$before" "$(git -C "$T/b" rev-parse HEAD)" "no commit made during the rebase"
}

test_notes_sync_second_run_keeps_stash_and_notice() {
  ns_setup
  printf 'line one\nremote change\n' > "$T/a/shared.md"
  ns --root "$T/a" > /dev/null 2>&1
  printf 'line one\nlocal change\n' > "$T/b/shared.md"
  ns --root "$T/b" > /dev/null 2>&1
  local rc=0
  ns --root "$T/b" > /dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "second run exit code"
  [ -f "$T/b/.sync-notice" ] && ok || fail "notice was deleted while the stash exists"
  assert_contains "$(git -C "$T/b" stash show -p 2> /dev/null)" "local change" "edit still in the stash"
}

test_notes_sync_refuses_when_work_files_are_tracked() {
  ns_setup
  mkdir -p "$T/a/work"
  printf 'v1\n' > "$T/a/work/w.md"
  git -C "$T/a" add -f work/w.md
  git -C "$T/a" commit -q -m track
  printf 'v2 secret-ish\n' > "$T/a/work/w.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_eq 0 "$(ns_remote_count)" "no sync commit pushed"
}

test_notes_sync_blocks_secret_on_line_starting_with_plus_plus() {
  ns_setup
  printf '++ token = abcdefgh12345678\n' > "$T/a/odd.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 1 "$rc" "exit code"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
}

test_notes_sync_keeps_index_md_out_of_commits() {
  ns_setup
  printf -- '- work/Meetings/x.md — private meeting\n' > "$T/a/INDEX.md"
  printf 'public\n' > "$T/a/pub.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  grep -qxF '/INDEX.md' "$T/a/.git/info/exclude" && ok || fail "/INDEX.md not in .git/info/exclude"
  local files
  files="$(git -C "$T/remote.git" ls-tree -r --name-only main)"
  assert_contains "$files" "pub.md" "public note is pushed"
  case $files in *INDEX.md*) fail "INDEX.md reached the remote" ;; *) ok ;; esac
}

test_notes_sync_refuses_when_index_md_is_tracked() {
  ns_setup
  printf 'v1\n' > "$T/a/INDEX.md"
  git -C "$T/a" add -f INDEX.md
  git -C "$T/a" commit -q -m track
  printf -- '- work/memory/x.md — work fact\n' > "$T/a/INDEX.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_eq 0 "$(ns_remote_count)" "no sync commit pushed"
}

test_notes_sync_refuses_work_file_unignored_by_negation() {
  ns_setup
  printf 'work/*\n!work/foo.md\n' > "$T/a/.gitignore"
  mkdir -p "$T/a/work"
  printf 'private\n' > "$T/a/work/foo.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_eq "" "$(git -C "$T/a" diff --cached --name-only)" "index is unstaged"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
  case $(git -C "$T/remote.git" ls-tree -r --name-only main) in *work*) fail "work/ reached the remote" ;; *) ok ;; esac
}

test_notes_sync_refuses_case_variant_of_work() {
  ns_setup
  mkdir -p "$T/a/Work"
  printf 'private\n' > "$T/a/Work/bar.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  case $(git -C "$T/remote.git" ls-tree -r --name-only main) in *[Ww]ork/*) fail "Work/ reached the remote" ;; *) ok ;; esac
}

test_notes_sync_scans_file_with_nul_byte() {
  ns_setup
  printf 'abc\000def\ntoken = abcdefgh12345678\n' > "$T/a/bin.md"
  local out rc=0
  out="$(ns --root "$T/a" 2>&1)" || rc=$?
  assert_eq 1 "$rc" "exit code"
  assert_contains "$out" "bin.md:2" "file and line are named"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
}

test_notes_sync_refuses_work_file_with_quote_in_name() {
  ns_setup
  printf 'work/*\n!work/we"ird.md\n' > "$T/a/.gitignore"
  mkdir -p "$T/a/work"
  printf 'private\n' > "$T/a/work/we\"ird.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_eq "" "$(git -C "$T/a" diff --cached --name-only)" "index is unstaged"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
  case $(git -C "$T/remote.git" ls-tree -r --name-only main) in *work*) fail "work/ reached the remote" ;; *) ok ;; esac
}

test_notes_sync_refuses_work_file_with_polish_letter_and_quote() {
  ns_setup
  printf 'work/*\n!work/*.md\n' > "$T/a/.gitignore"
  mkdir -p "$T/a/work"
  printf 'private\n' > "$T/a/work/zażółć\"x.md"
  local rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_eq "" "$(git -C "$T/a" diff --cached --name-only)" "index is unstaged"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
  case $(git -C "$T/remote.git" ls-tree -r --name-only main) in *work*) fail "work/ reached the remote" ;; *) ok ;; esac
}

test_notes_sync_scans_secret_after_nul_on_same_line() {
  ns_setup
  # mawk and BWK awk end a record at NUL; force mawk when installed so the test bites on GNU systems.
  if command -v mawk > /dev/null 2>&1; then
    mkdir -p "$T/shim"
    ln -sf "$(command -v mawk)" "$T/shim/awk"
    export PATH="$T/shim:$PATH"
  fi
  printf 'harmless\000password: hunter2hunter2\n' > "$T/a/bin.md"
  local out rc=0
  out="$(ns --root "$T/a" 2>&1)" || rc=$?
  assert_eq 1 "$rc" "exit code"
  assert_contains "$out" "bin.md:1" "file and line are named"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
}

test_notes_sync_scan_ignores_diff_attributes_and_noprefix() {
  ns_setup
  printf '* -diff\n' > "$T/a/.gitattributes"
  git -C "$T/a" config diff.noprefix true
  printf 'fine\ntoken = abcdefgh12345678\n' > "$T/a/creds.md"
  local out rc=0
  out="$(ns --root "$T/a" 2>&1)" || rc=$?
  assert_eq 1 "$rc" "exit code"
  assert_contains "$out" "creds.md:2" "file and line are named"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
}

test_notes_sync_secret_hit_leaves_lasting_notice_without_value() {
  ns_setup
  printf 'fine\ntoken = abcdefgh12345678\n' > "$T/a/creds.md"
  ns --root "$T/a" > /dev/null 2>&1
  local n="$T/a/.git/notes-sync.secret-notice"
  [ -f "$n" ] && ok || fail "secret notice missing"
  assert_contains "$(cat "$n" 2> /dev/null)" "creds.md:2" "notice names file:line"
  assert_contains "$(cat "$n" 2> /dev/null)" "notes-sync-allow" "notice explains the allow list"
  case $(cat "$n" 2> /dev/null) in *abcdefgh12345678*) fail "notice leaks the secret value" ;; *) ok ;; esac
  ns --root "$T/a" --pull-only > /dev/null 2>&1
  [ -f "$n" ] && ok || fail "pull-only run deleted the secret notice"
}

test_notes_sync_allow_list_skips_listed_paths_only() {
  ns_setup
  printf 'secretName: my-app-secret-value\n' > "$T/a/k8s.md"
  printf 'token = abcdefgh12345678\n' > "$T/a/other.md"
  printf '# false positives\nk8s.md\n' > "$T/a/.git/info/notes-sync-allow"
  local out rc=0
  out="$(ns --root "$T/a" 2>&1)" || rc=$?
  assert_eq 1 "$rc" "unlisted path still blocks"
  assert_contains "$out" "other.md:1" "unlisted hit named"
  case $out in *k8s.md*) fail "listed path was reported" ;; *) ok ;; esac
  rm "$T/a/other.md"
  rc=0
  ns --root "$T/a" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "listed path does not block"
  assert_eq 1 "$(ns_remote_count)" "synced"
  assert_missing "$T/a/.git/notes-sync.secret-notice"
}

# work_setup: personal vault $T/a (remote $T/remote.git) with work/ ignored, plus work/ as its own repo
# with its own bare remote $T/work-remote.git.
work_setup() {
  ns_setup
  git init -q --bare -b main "$T/work-remote.git"
  mkdir -p "$T/a/work"
  git -C "$T/a/work" init -q -b main
  git -C "$T/a/work" remote add origin "$T/work-remote.git"
  printf 'incident notes\n' > "$T/a/work/n.md"
}

test_notes_sync_work_mode_syncs_the_nested_repo_only() {
  work_setup
  local rc=0
  ns --work --root "$T/a/work" > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_eq 1 "$(git -C "$T/work-remote.git" log --format=%s main | grep -c '^sync$')" "work remote has the commit"
  assert_eq 0 "$(ns_remote_count)" "personal remote untouched"
  assert_eq "" "$(git -C "$T/a" status --porcelain)" "personal vault stays clean"
}

test_notes_sync_work_mode_defaults_root_to_vault_work() {
  work_setup
  local rc=0
  NOTES_DIR="$T/a" ns --work > /dev/null 2>&1 || rc=$?
  assert_eq 0 "$rc" "exit code"
  assert_eq 1 "$(git -C "$T/work-remote.git" log --format=%s main | grep -c '^sync$')" "work remote has the commit"
}

test_notes_sync_work_mode_refuses_without_own_repo() {
  ns_setup
  mkdir -p "$T/a/work"
  printf 'x\n' > "$T/a/work/n.md"
  local out rc=0
  out="$(ns --work --root "$T/a/work" 2>&1)" || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_contains "$out" "not its own git repository" "reason"
}

test_notes_sync_work_mode_refuses_the_personal_remote() {
  work_setup
  git -C "$T/a/work" remote set-url origin "$T/remote.git"
  local out rc=0
  out="$(ns --work --root "$T/a/work" 2>&1)" || rc=$?
  assert_eq 3 "$rc" "exit code"
  assert_contains "$out" "personal vault's remote" "reason"
  assert_eq 0 "$(ns_remote_count)" "nothing pushed"
}

test_notes_sync_work_mode_scans_for_secrets() {
  work_setup
  printf 'token = abcdefgh12345678\n' > "$T/a/work/creds.md"
  local out rc=0
  out="$(ns --work --root "$T/a/work" 2>&1)" || rc=$?
  assert_eq 1 "$rc" "exit code"
  assert_contains "$out" "creds.md:1" "hit named"
  assert_eq 0 "$(git -C "$T/work-remote.git" log --format=%s main 2> /dev/null | grep -c '^sync$')" "nothing pushed"
}
