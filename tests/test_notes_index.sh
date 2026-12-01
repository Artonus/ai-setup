#!/usr/bin/env bash
# Tests for tools/bin/notes-index.

ni() { python3 "$ROOT/tools/bin/notes-index" "$@"; }

# ni_note FILE DESCRIPTION [TAGS] [UPDATED]: writes a note with frontmatter.
ni_note() {
  mkdir -p "$(dirname "$1")"
  printf -- '---\ndescription: %s\ntags: %s\nupdated: %s\n---\nbody\n' "$2" "${3:-[]}" "${4:-2026-01-01}" > "$1"
}

test_notes_index_lists_described_notes_with_tags() {
  local v="$T/vault" out
  ni_note "$v/Ideas/retry.md" "Retry job owner" "[billing]"
  ni --root "$v" > /dev/null
  out="$(cat "$v/INDEX.md")"
  assert_contains "$out" "Retry job owner [billing]" "description and tags are listed"
  assert_contains "$out" "- Ideas/retry.md — " "relative path is listed"
}

test_notes_index_puts_memory_before_other_notes() {
  local v="$T/vault" out first
  ni_note "$v/Ideas/newer.md" "Other" "[]" "2030-01-01"
  ni_note "$v/memory/m.md" "Mem" "[]" "2020-01-01"
  ni --root "$v" > /dev/null
  first="$(grep -n '^- ' "$v/INDEX.md" | head -1)"
  assert_contains "$first" "memory/m.md" "memory comes first"
  out="$(cat "$v/INDEX.md")"
  assert_contains "$out" "Ideas/newer.md" "other notes still listed"
}

test_notes_index_respects_max_lines() {
  local v="$T/vault" i n last
  for i in $(seq 1 150); do ni_note "$v/Ideas/n$i.md" "Note $i"; done
  ni --root "$v" --max-lines 100 > /dev/null
  n="$(wc -l < "$v/INDEX.md" | tr -d ' ')"
  last="$(tail -1 "$v/INDEX.md")"
  [ "$n" -le 100 ] && ok || fail "index has $n lines, expected at most 100"
  assert_contains "$last" "more notes" "last line reports the cut"
}

test_notes_index_survives_malformed_input() {
  local v="$T/vault" rc=0
  mkdir -p "$v/Zettlekasten"
  ni_note "$v/Programming Languages/c sharp.md" "Spaced path"
  : > "$v/empty.md"
  printf -- '---\ndescription: never closed\n' > "$v/broken.md"
  ni_note "$v/Zettlekasten/Żółć notatka.md" "Polish name"
  ni --root "$v" > /dev/null 2>&1 || rc=$?
  assert_eq "0" "$rc" "exit code"
  assert_contains "$(cat "$v/INDEX.md")" "- Zettlekasten/Żółć notatka.md — Polish name" "unicode path listed"
  assert_contains "$(cat "$v/INDEX.md")" "- Programming Languages/c sharp.md — Spaced path" "path with spaces listed"
  assert_contains "$(cat "$v/INDEX.md")" "- (root)/ — 2 notes without description (search with rg)" "empty and broken notes are summed"
}

test_notes_index_work_only_when_present() {
  local v="$T/vault"
  ni_note "$v/Ideas/a.md" "A"
  ni --root "$v" > /dev/null
  case "$(cat "$v/INDEX.md")" in *"work/"*) fail "no work/ lines expected" ;; *) ok ;; esac
  ni_note "$v/work/memory/x.md" "Work mem"
  ni --root "$v" > /dev/null
  assert_contains "$(cat "$v/INDEX.md")" "- work/memory/x.md — Work mem" "work memory listed"
}

test_notes_index_skips_itself_and_dot_directories() {
  local v="$T/vault" out
  ni_note "$v/Ideas/a.md" "A"
  ni_note "$v/.obsidian/hidden.md" "Hidden"
  ni_note "$v/Templates/t.md" "Tpl"
  ni --root "$v" > /dev/null
  ni --root "$v" > /dev/null
  out="$(cat "$v/INDEX.md")"
  assert_eq "1" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "exactly one line: no INDEX.md summary, hidden or Templates notes"
  assert_contains "$out" "- Ideas/a.md — A" "real note listed"
}

test_notes_index_summarises_undescribed_notes_singular_and_plural() {
  local v="$T/vault" out
  mkdir -p "$v/One" "$v/Two"
  printf 'plain\n' > "$v/One/a.md"
  printf 'plain\n' > "$v/Two/a.md"; printf 'plain\n' > "$v/Two/b.md"
  ni --root "$v" > /dev/null
  out="$(cat "$v/INDEX.md")"
  assert_contains "$out" "- One/ — 1 note without description (search with rg)" "singular"
  assert_contains "$out" "- Two/ — 2 notes without description (search with rg)" "plural"
}
