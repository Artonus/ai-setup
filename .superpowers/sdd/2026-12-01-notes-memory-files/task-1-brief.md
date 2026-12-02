### Task 1: `notes-index`

**Files:** Create `tools/bin/notes-index`, `tests/test_notes_index.sh`.

**Interfaces:** Produces `notes-index [--root DIR] [--max-lines N]` (default root `${NOTES_DIR:-~/Notes}`, N=100). It writes `<root>/INDEX.md` atomically and prints its path. Importable functions: `parse_frontmatter(text: str) -> dict` (keys `description: str`, `tags: list[str]`, `updated: str`; `{}` when missing or malformed) and `build_index(root: Path, max_lines: int = 100) -> str`.

Index format: one line per note, `- <relative path> — <description> [tag, tag]`. Order: `memory/`, then `work/memory/`, then the rest by `updated` descending, then path. Notes without `description` are not listed; they are summed per top-level folder as `- <folder>/ — N notes without description (search with rg)`. When over the limit, the last line is `- … N more notes (use rg)`. Skipped: dot-directories, `INDEX.md`, `Templates`, `Excalidraw`, `Files`, `docs`. `work/` is included only if the directory exists.

- [ ] **Step 1: Write the failing tests** in `tests/test_notes_index.sh`, building fixture vaults under `$T`:
  - `test_notes_index_lists_described_notes_with_tags`: a note with `description: Retry job owner` and `tags: [billing]` yields a line containing `Retry job owner [billing]`.
  - `test_notes_index_puts_memory_before_other_notes`.
  - `test_notes_index_respects_max_lines`: 150 described notes, `--max-lines 100` gives at most 100 lines and a last line containing `more notes`.
  - `test_notes_index_survives_malformed_input`: an empty file, a note with unterminated frontmatter, `Zettlekasten/Żółć notatka.md`, a folder `Programming Languages/` give exit 0 and no crash.
  - `test_notes_index_work_only_when_present`: no `work/` means no `work/` lines; with `work/memory/x.md` it is listed.
  - `test_notes_index_skips_itself_and_dot_directories`.
- [ ] **Step 2:** Run `bash tests/run.sh 2>&1 | grep -A2 notes_index`. Expected: FAIL (script missing).
- [ ] **Step 3:** Implement `tools/bin/notes-index` (executable) to the interface above; parse frontmatter by hand (no YAML library), tolerate `tags: [a, b]` and `tags: a, b`.
- [ ] **Step 4:** Run `bash tests/run.sh`. Expected: all `test_notes_index_*` pass, no other test regresses.
- [ ] **Step 5: Commit** `feat(notes): add notes-index`.

