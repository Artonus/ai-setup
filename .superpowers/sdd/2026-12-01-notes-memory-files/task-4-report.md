# Task 4 report: skill notes
Built shared/skills/notes/SKILL.md (53 lines): layout, frontmatter, recall, store rules, tools. AGENTS.md, trilium skill and MCP config untouched.
TDD: RED `focus.sh <repo> layout` -> "FAIL: missing shared/skills/notes/SKILL.md; 170 passed, 1 failed". GREEN -> "174 passed, 0 failed". Full `bash tests/run.sh` -> "1291 passed, 0 failed".
Files: shared/skills/notes/SKILL.md, tests/test_layout.sh (new test plus the pre-existing removal of the agent-memory-smoke test, committed per ruling 1).
Self-review: all brief rules covered. Concern: skill says it "replaces" the old Memory/Notes rules though those still exist until the later task.
