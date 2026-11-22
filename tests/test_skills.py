"""Guards for skill metadata size and harness parity (token economy)."""

from pathlib import Path
import re
import unittest


REPO = Path(__file__).resolve().parents[1]
CLAUDE_SKILLS = REPO / ".claude/skills"
CLAUDE_AGENTS = REPO / ".claude/agents"
SHARED_SKILLS = REPO / ".agents/skills"
MAX_DESCRIPTION = 350
MAX_ALWAYS_LOADED = 4000
# Pipeline agents whose shared skill differs on purpose (invocation prefix, delegation).
HARNESS_SPECIFIC = {"executor-auto", "implementer-auto", "orchestrator", "todo-planner"}
CLAUDE_ONLY = {"security-scan", "perf-scan"}
SKILLS_GUIDE = REPO / "workflow/templates/skills-guide.md"
NOT_PLANNED = {"commit-pr-conventions"}
# Generic names in prose ("`/name`", "`$skill-name`") and harness built-ins, not workflow commands.
PLACEHOLDER_COMMANDS = {"name", "nome", "skill-name", "nome-da-skill", "skills"}  # used by whoever commits, never chosen per step or task


def frontmatter(path):
    text = path.read_text()
    match = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not match:
        raise AssertionError(f"{path} has no frontmatter")
    fields, current = {}, None
    for line in match.group(1).splitlines():
        key = re.match(r"^([\w-]+):\s*(.*)$", line)
        if key:
            current = key.group(1)
            value = key.group(2)
            fields[current] = "" if value in (">-", ">", "|") else value
        elif current:
            fields[current] = (fields[current] + " " + line.strip()).strip()
    return fields


def body(path):
    return re.sub(r"\A---\n.*?\n---\n", "", path.read_text(), count=1, flags=re.S)


class SkillTests(unittest.TestCase):
    def test_technical_skills_are_mirrored(self):
        for skill in sorted(CLAUDE_SKILLS.iterdir()):
            shared = SHARED_SKILLS / skill.name / "SKILL.md"
            self.assertTrue(shared.is_file(), skill.name)
            self.assertEqual((skill / "SKILL.md").read_text(), shared.read_text(), skill.name)

    def test_names_match_folders_and_descriptions_are_short(self):
        for path in sorted(SHARED_SKILLS.glob("*/SKILL.md")):
            fields = frontmatter(path)
            with self.subTest(skill=path.parent.name):
                self.assertEqual(fields.get("name"), path.parent.name)
                description = fields.get("description", "")
                self.assertTrue(description)
                self.assertLessEqual(len(description), MAX_DESCRIPTION)

    def test_pipeline_agents_match_shared_skills(self):
        for agent in sorted(CLAUDE_AGENTS.glob("*.md")):
            name = agent.stem
            with self.subTest(agent=name):
                self.assertLessEqual(len(frontmatter(agent).get("description", "")), MAX_DESCRIPTION)
                if name in CLAUDE_ONLY:
                    continue
                shared = SHARED_SKILLS / name / "SKILL.md"
                self.assertTrue(shared.is_file(), name)
                if name not in HARNESS_SPECIFIC:
                    self.assertEqual(body(agent), body(shared), name)

    def test_skills_guide_names_existing_skills(self):
        table = SKILLS_GUIDE.read_text().split("## By kind of change", 1)[1]
        named = set(re.findall(r"`([a-z0-9-]+)`", table))
        self.assertTrue(named)
        for name in sorted(named):
            with self.subTest(skill=name):
                self.assertTrue((CLAUDE_SKILLS / name / "SKILL.md").is_file())
                self.assertTrue((SHARED_SKILLS / name / "SKILL.md").is_file())
        covered = {path.name for path in CLAUDE_SKILLS.iterdir()}
        self.assertEqual(covered - named - NOT_PLANNED, set(), "skills missing from the guide")

    def test_agent_models_and_effort_are_valid(self):
        for agent in sorted(CLAUDE_AGENTS.glob("*.md")):
            fields = frontmatter(agent)
            with self.subTest(agent=agent.stem):
                self.assertIn(fields.get("model", "inherit"), {"haiku", "sonnet", "opus", "inherit"})
                if "effort" in fields:
                    self.assertIn(fields["effort"], {"low", "medium", "high", "xhigh", "max"})
                    self.assertNotEqual(fields.get("model"), "haiku", "haiku runs without an effort setting")

    def test_documented_commands_exist(self):
        docs = ["CLAUDE.md", "GEMINI.md", "AGENTS.md", "README.md", ".agents/rules/rules.md"]
        docs += [str(path.relative_to(REPO)) for path in CLAUDE_AGENTS.glob("*.md")]
        technical = {path.name for path in CLAUDE_SKILLS.iterdir()}
        docs += [
            str(path.relative_to(REPO)) for path in SHARED_SKILLS.glob("*/SKILL.md")
            if path.parent.name not in technical
        ]
        known = {path.stem for path in CLAUDE_AGENTS.glob("*.md")}
        known |= {path.name for path in SHARED_SKILLS.iterdir()}
        for name in docs:
            text = (REPO / name).read_text()
            for command in sorted(set(re.findall(r"`(?:/|\$|<p>)([a-z][a-z0-9-]*)", text))):
                if command in PLACEHOLDER_COMMANDS:
                    continue
                with self.subTest(doc=name, command=command):
                    self.assertTrue(command in known, f"unknown command {command}")

    def test_always_loaded_instructions_stay_small(self):
        for name in ("CLAUDE.md", "GEMINI.md", ".agents/rules/rules.md"):
            with self.subTest(file=name):
                self.assertLessEqual(len((REPO / name).read_text()), MAX_ALWAYS_LOADED)


if __name__ == "__main__":
    unittest.main()
