"""Checks for workflow/queue.sh and workflow/context.sh in a throwaway project."""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]


class ScriptTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory(prefix="ai-workflow-scripts-")
        self.addCleanup(workspace.cleanup)
        self.project = Path(workspace.name)
        for name in ("queue.sh", "context.sh", "codebase-map.md", "project-memory.md", "definition.md"):
            self.write(f"workflow/{name}", (REPO / "workflow" / name).read_text())
        for folder in ("todo", "in-progress", "to-review", "done"):
            (self.project / "workflow/tasks" / folder).mkdir(parents=True)

    def write(self, relative, text):
        path = self.project / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def run_script(self, name, *args):
        result = subprocess.run(["bash", str(self.project / "workflow" / name), *args],
                                capture_output=True, text=True, cwd=self.project)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def queue(self):
        lines = self.run_script("queue.sh", "tasks").splitlines()
        return {line.split()[1].rsplit("/", 1)[1]: line for line in lines}

    def test_queue_classifies_blocked_dependent_and_ready_items(self):
        template = (REPO / "workflow/templates/manual-task.md").read_text()
        manual = self.write("workflow/manual-tasks/01-create-db.md", template)
        self.write("workflow/tasks/done/01-setup.md", "# Setup\n")
        self.write("workflow/tasks/to-review/02-schema.md", "# Schema\n")
        self.write("workflow/tasks/todo/03-api.md", "# API\n**Depends:** 01, 02-schema\n")
        self.write("workflow/tasks/todo/04-db.md",
                   "# DB\n**Depends:** —\n\n## Blocked\nNeeds `workflow/manual-tasks/01-create-db.md`.\n")
        self.write("workflow/tasks/todo/05-users.md", "# Users\n**Depends:** 04\n")
        self.write("workflow/tasks/todo/06-decide.md", "# Decide\n\n## Blocked\nrejected after 2 fix rounds\n")
        self.write("workflow/tasks/todo/07-fix.md", "# Fix\n\n## Review\n### Round 1\n1. x\n")
        self.write("workflow/tasks/in-progress/08-cut.md", "# Cut\n")

        items = self.queue()
        self.assertTrue(items["03-api.md"].startswith("ready"), items["03-api.md"])
        self.assertIn("manual task pending", items["04-db.md"], "the template's Status line is not done")
        self.assertTrue(items["05-users.md"].startswith("waits"))
        self.assertIn("depends on 04 (todo)", items["05-users.md"])
        self.assertIn("needs you: rejected after 2 fix rounds", items["06-decide.md"])
        self.assertIn("(fix round)", items["07-fix.md"])
        self.assertTrue(items["08-cut.md"].startswith("interrupted"))

        manual.write_text(template.replace("**Status:** `pending` | `done`", "**Status:** `done`"))
        items = self.queue()
        self.assertTrue(items["04-db.md"].startswith("ready"), items["04-db.md"])
        self.assertTrue(items["05-users.md"].startswith("waits"), "04 still has to finish")

    def test_steps_wait_for_steps_blocked_earlier(self):
        for folder in ("todo", "done"):
            (self.project / "workflow/steps" / folder).mkdir(parents=True)
        self.write("workflow/steps/todo/02-b.md", "# B\n\n## Blocked\nwaits for 01-a\n")
        self.assertIn("waits for 01", self.run_script("queue.sh", "steps"))
        self.write("workflow/steps/done/01-a.md", "# A\n")
        self.assertTrue(self.run_script("queue.sh", "steps").startswith("ready"))

    def test_context_prints_the_worker_start_in_one_call(self):
        self.write("workflow/definition.md",
                   "# Project Definition\n\n**Project:** Shop\n\n## Overview\nmarketing prose\n\n"
                   "## Tech stack\nNestJS\n\n## Users\nbuyers\n\n## Conventions\ncamelCase\n")
        self.write("workflow/decisions/01-db.md",
                   "# 01 — Use Postgres\n\n**Status:** `accepted`\n\n## Decision\n\n> We will use Postgres.\n")
        self.write(".claude/skills/test-strategy/SKILL.md", "---\nname: test-strategy\n---\nTEST RULES\n")
        self.write(".agents/skills/api-design/SKILL.md", "---\nname: api-design\n---\nAPI RULES\n")
        self.write("workflow/tasks/todo/01-x.md", "# X\n\n**Skills:** `api-design`, `test-strategy`, `ghost`\n")

        out = self.run_script("context.sh", "workflow/tasks/todo/01-x.md", "--with", "test-strategy")
        self.assertIn("**Skills:** `api-design`", out)
        self.assertIn("NestJS", out)
        self.assertIn("camelCase", out)
        self.assertNotIn("marketing prose", out)
        self.assertNotIn("buyers", out)
        self.assertIn("- 01-db.md [accepted] We will use Postgres.", out)
        self.assertEqual(out.count("TEST RULES"), 1, "a skill is printed once")
        self.assertIn("API RULES", out)
        self.assertNotIn("name: api-design", out, "frontmatter is dropped")
        self.assertIn("skill: ghost ===\n(not in this project", out)
        self.assertIn("(empty: fill it in", out)
        self.assertIn("(no entries)", out)

        self.write("workflow/codebase-map.md", "# Codebase Map\n\n> header\n\n## Layout\n\n- `src/` → code\n")
        self.assertIn("- `src/` → code", self.run_script("context.sh"))


if __name__ == "__main__":
    unittest.main()
