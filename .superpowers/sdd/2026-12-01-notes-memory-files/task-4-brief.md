### Task 4: Skill `notes`

**Files:** Create `shared/skills/notes/SKILL.md`; modify `tests/test_layout.sh`.

**Interfaces:** Produces skill name `notes`. Frontmatter `description` triggers on: recalling or storing facts, asking what was decided or learned, saving notes, anything about `~/Notes`.

- [ ] **Step 1: Write the failing test** `test_layout_notes_skill_exists_with_frontmatter` in `tests/test_layout.sh`: the file exists, starts with `---`, has `name: notes` and a `description:` line.
- [ ] **Step 2:** Run the suite. Expected: FAIL.
- [ ] **Step 3:** Write the skill. Content: layout and `NOTES_DIR`; frontmatter fields; recall procedure (read the injected index, `rg` names, descriptions and tags, read only matching files); store rules (one fact per file, edit in place, dated, work content under `work/`, never secrets, no deletion without confirmation); the vocabulary rule for tags (reuse existing tags); when a session has nothing worth storing it says so in one line. Link the old rules it replaces: Memory and Notes sections of `shared/AGENTS.md` and `shared/skills/trilium-notes`.
- [ ] **Step 4:** Run the suite. Expected: PASS.
- [ ] **Step 5: Commit** `feat(skills): add notes skill`.

