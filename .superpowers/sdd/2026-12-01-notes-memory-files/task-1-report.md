# Task 1 report: notes-index

Built `tools/bin/notes-index` (executable, python3 stdlib, 3.9-safe) with `parse_frontmatter`, `build_index`, CLI `--root`/`--max-lines`, atomic write (tempfile + os.replace), prints the INDEX.md path. Tests in `tests/test_notes_index.sh` (6 tests, `test_notes_index_` prefix, CLI only).

TDD
- RED: `bash tests/run.sh 2>&1 | grep -A2 notes_index` -> "can't open file .../tools/bin/notes-index" for every test, assertions failed.
- GREEN: notes_index tests alone: `11 passed, 0 failed`; full `bash tests/run.sh`: `1189 passed, 0 failed`.

Files: tools/bin/notes-index, tests/test_notes_index.sh. Commit `feat(notes): add notes-index` (test_layout.sh untouched, not committed).

Self-review / choices
- Named skips (Templates, Excalidraw, Files, docs) apply at top level only; dot-directories at any depth; INDEX.md at root only.
- No header line; truncation reserves the last line for "- … N more notes (use rg)"; undescribed-folder summary lines come after described notes and count toward the limit. Root-level notes without description are summed as `(root)/`.
- Notes with `updated` missing sort last among the rest (empty string).
- Tags: `[a, b]`, `a, b`, and `- a` list forms.

Concerns: none. Full suite takes several minutes.

## Fix round 1
Changed: skip test now asserts exactly one INDEX.md line (INDEX.md would add a `(root)/` summary); malformed test indexes `Programming Languages/c sharp.md` and the Polish path with exact lines and checks the `(root)/ — 2 notes` summary; new test for singular/plural summary; code now prints "1 note without description".
Command: bash on a harness that sources tests/lib.sh + tests/test_notes_index.sh. GREEN: `16 passed, 0 failed`. Mutant (INDEX.md skip disabled): `FAIL: exactly one line ... (expected '1', got '2')`, 15 passed 1 failed; restored.
Commit: test(notes): tighten notes-index tests.
