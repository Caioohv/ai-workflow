<!-- ai-workflow:begin -->
# Codex AI Workflow

This project shares its task and step pipelines with Claude Code and Antigravity.
Use the skills in `.agents/skills/`; `.claude/agents/` and `.agents/rules/` are
configuration for the other harnesses, not Codex agent registrations or rules.

## Project context

- Read `workflow/definition.md` and `workflow/project-memory.md` before planning,
  implementing, executing, or reviewing work. If the definition is a placeholder,
  infer context from the repository; use `$discover` when asked to define it.
- For UI work, read `workflow/design.md` and apply `frontend-components` plus the
  framework skill. Use `$design-system` when the design system needs defining.
- Skim `workflow/decisions/` and follow accepted ADRs relevant to the work; record
  new significant technical decisions there with `adr-decisions`.
- Load the skills named on the step's or task's **Skills** line (chosen with
  `workflow/templates/skills-guide.md`); otherwise load only the relevant ones.
- Workers start with `workflow/context.sh <task or step>`: one call prints the file,
  the stack and conventions, project memory, the codebase map, an ADR index and the
  skills on its **Skills** line.
- Record non-obvious solutions and gotchas in `workflow/project-memory.md`, and where
  code lives in `workflow/codebase-map.md` when structure changes.
- `workflow/queue.sh tasks|steps` lists which items are ready, blocked or waiting.

## Workflow entry points

Invoke a skill with `$skill-name` followed by its input, or ask for it by name.

| Goal | Skill and input |
|------|-----------------|
| Get oriented: next step and options | `$orchestrator [question]` |
| Define the project | `$discover` |
| Define design tokens | `$design-system` |
| Create a task spec | `$spec-creator <brief>` or `$spec-creator-auto <brief>` |
| Process all pending tasks: implement, review, commit | `$implementer-auto [N]` (review batch size, default 5) |
| Implement one task without committing | `$implementer workflow/tasks/todo/NN-slug.md` |
| Review tasks | `$reviewer workflow/tasks/to-review/NN-slug.md`, or `$reviewer` for all of `to-review/` as one batch |
| Audit security or performance (read-only report) | audit mode of `secure-coding` or `performance` |
| Plan a todo list | `$todo-planner <description>` |
| Expand a todo list | `$define-steps <todo-path>` or `$define-steps-auto <todo-path>` |
| Execute one step | `$executor workflow/steps/todo/NN-slug.md` |
| Process all pending steps with commits | `$executor-auto` |

## Shared state

- Tasks: `workflow/tasks/todo/` → `in-progress/` → `to-review/` → `done/`; the folder
  is the status. Rejection appends a `## Review` round to the same file and sends it
  back to `todo/`; the next run fixes only those issues, and review never fixes code.
  `Review: now` tasks are reviewed at once, `batch` tasks every N (default 5).
- Steps: `workflow/steps/todo/` → `in-progress/` → `done/`, with a summary appended;
  a blocked step goes back to `todo/` with a `## Blocked` note and is retried next run.
- Todo lists: `workflow/todos/NN-slug-todo.md`, a flat numbered list consumed by
  `define-steps`. Specs use zero-padded numbers and hyphenated slugs.
- Use `workflow/templates/task.md` and `workflow/templates/design.md` where applicable.
- When the user must act (server, database, credentials, third-party services), write
  `workflow/manual-tasks/NN-slug.md` from `workflow/templates/manual-task.md`: copy-paste
  commands grouped by where to run them, real project values, a check, what it unblocks.
- Advance statuses only after completing the corresponding work and verification
  (`workflow/verify.sh` runs the existing lint, typecheck, test and build compactly,
  keeps full logs in `workflow/.verify/` to grep and skips checks that already passed
  on the same code; use it instead of raw `npm run` scripts, narrowed with
  `--changed test` or `test -- <file>` while iterating, and in full once before advancing;
  steps under executor-auto use `--changed` and the run ends with the full suite).
- Spend tokens on the change: `grep -n` before reading, line ranges of large files,
  and the skills' fixed report formats.
  Report blockers and keep incomplete work out of `done/`.
- Direct requests do not require creating a spec or step unless the user asks for
  that pipeline. Keep existing workflow state intact when changing harnesses.

## Automated orchestration

When an auto skill is invoked, process items sequentially. If subagent tools are
available, create a fresh worker for each implementation/execution and a separate
worker for review; continue those same workers for a task's fix rounds when the
tool allows it. When the tool lets you choose a model or reasoning effort, use
a fast model with low effort for orchestration, planning and steps, a capable one
for implementation, and the strongest for review and security audits. Give each worker the exact skill file to read, the item path,
and the shared context files; a skill name is not a registered Codex agent type.
Wait for completion and verify the expected file transition before proceeding.

If delegation is unavailable, follow the worker skill directly, then perform the
review as a separate pass. Disclose that review used the same session. Do not
claim an independent review or start nested Codex processes to bypass permissions.
Track skipped items so a blocker left in `todo/` is not retried forever. Stop
when no eligible items remain, and report any remaining blockers.

For commits, apply `commit-pr-conventions`, stage only changes belonging to the
current item, and include its workflow file transition. Preserve unrelated local
changes and respect the session's approval and sandbox settings.
<!-- ai-workflow:end -->
