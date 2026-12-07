---
name: skill-authoring
description: >-
  Write or change a skill for this workflow: decide if a skill is the right
  place, a short description with triggers, a body of rules, defaults and a
  checklist instead of theory, an Out of scope section naming siblings, and the
  same file for every harness. Triggers: new skill, SKILL.md, edit a skill,
  skill description, skill not triggering.
---

A skill is worth it when the same rules would otherwise be explained again in several tasks, and the model gets them wrong without them. Everything else has a better home:

| Knowledge | Goes in |
|---|---|
| a one-off gotcha | `workflow/project-memory.md` |
| why a technical choice was made | an ADR in `workflow/decisions/` |
| where code lives, examples to copy | `workflow/codebase-map.md` |
| product scope, stack, conventions | `workflow/definition.md` |

## Format

- `.claude/skills/<name>/SKILL.md` for Claude Code and the identical file in `.agents/skills/<name>/SKILL.md` for Codex and Antigravity. `<name>` is lowercase and hyphenated, and equals the `name` field.
- **Frontmatter:** `name` and `description` only.
  - The description sits in every agent's context, so keep it at most 350 characters: what the skill does, then `Triggers:` with the words a task or the user would actually write.
  - Boundaries with other skills never go in the description.
- **Body:** under ~120 lines, in this order:
  1. one paragraph on what the skill decides;
  2. rules and project defaults (imperative, specific, with the default library or pattern named);
  3. one short example only where the shape matters;
  4. a self-check checklist; a ✘ list if the skill has an audit mode;
  5. `## Out of scope`, naming the sibling skill that owns each neighbor topic.
- Leave out what the model already knows: definitions, history, motivation essays.
- **Orthogonal:**
  - Architecture skills never name a framework.
  - Framework skills cover mechanics and delegate architecture.
  - When two skills would say the same thing, one owns it and the other points to it.
- **No interactive flow:** never an interview, `init` or setup inside a skill. Workers run unattended; product context comes from `definition.md`.

## Making planners use it

Planners fill each step's or task's **Skills** line from the skills available in the session, matching their descriptions. To make them prefer a project skill, add it to the skill preferences in `workflow/definition.md`. Don't edit `workflow/templates/skills-guide.md`: `setup.sh --update` replaces it.

In the ai-workflow framework repository itself, also:
- add a row to the skills guide and to the README skills tables;
- run `python3 -B -m unittest discover -s tests`, which checks the mirror, the description size and the guide's coverage.

## Check it works

- Run a real task or step that names the skill on its **Skills** line.
- A rule the worker ignored or applied wrongly is unclear: rewrite it as a concrete instruction or example.
- A skill that didn't load when it should have has the wrong triggers: fix the description.

## Self-check

- [ ] A skill is the right home (see the table above).
- [ ] Description ≤ 350 characters with triggers; no boundaries in it.
- [ ] Body is rules, defaults and a checklist, under ~120 lines; Out of scope names siblings.
- [ ] Identical in `.claude/skills/` and `.agents/skills/`.

## Out of scope

- Commit messages for the change → `commit-pr-conventions`.
- Recording the decision behind a new convention → `adr-decisions`.
