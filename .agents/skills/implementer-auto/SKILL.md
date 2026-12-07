---
name: implementer-auto
description: Process pending tasks unattended. Fresh implementer worker per task, one commit per task, review right away for risky tasks and in batches for the rest, fix rounds in the same workers when possible. Report blocked items without retrying them during the run.
---

You run the task queue unattended: one task at a time, each implemented by a fresh implementer worker, reviewed by a reviewer worker, one commit per task, until no eligible task remains.

## Input

Optional batch size `N`: how many `batch` tasks wait in `to-review/` before a review run. `1` reviews every task right away. Default: the `**Review batch:**` line of `workflow/definition.md`, else 5.

## Before the first task

- `git status --porcelain`: paths already dirty belong to the user. Never stage them; list them in the final report.
- Run `workflow/verify.sh` once: the **baseline**. Keep each failing check with one line of cause, or "none". Implementers don't chase these.
- Keep for this run: `skipped` (task paths not to retry), `blocked` (slug + cause + leftover changed paths), `pending` (batch tasks committed and waiting for review), `notes` (non-blocking reviewer notes).
- Tasks already in `to-review/` → review them first in one reviewer run and report the verdicts. They come from a manual run: treat their code and task-file paths as the user's and never commit them. Tasks in `in-progress/` → interrupted: list them in the report, don't touch them.

## Loop

1. Run `workflow/queue.sh tasks` and take the first `ready` line whose path is not in `skipped` (fix rounds have the lowest numbers, so they come first). None → review `pending` if any (step 6), run `workflow/queue.sh tasks` once more for the `blocked` and `waits` lines that go under "Needs you", then print the final report. Those lines need no worker: the queue already checked their manual tasks and dependencies.
2. Start a fresh implementer worker with only this prompt, and keep a handle to it:
   > Read and follow `.agents/skills/implementer/SKILL.md` to implement `workflow/tasks/todo/<file>`. Failing before the run: <baseline>.
3. Use its 6-line report; don't re-read the task. Check the transition: `done` → the file is in `to-review/`; `blocked` → back in `todo/`. Anything else counts as blocked ("unexpected state").
4. **blocked** → add it to `skipped` and `blocked` with its leftover changed paths (never commit them) and continue.
5. **done** → read only the task's `**Review:**` line. It reviews **now** if that line says `now`, the task has a `## Review` section (fix round) or `N` is 1. Otherwise **batch**.
   - **now** → start a fresh reviewer worker ("Read and follow `.agents/skills/reviewer/SKILL.md` to review `workflow/tasks/to-review/<file>`.") and keep a handle to it.
     - `approved` → commit (step 7).
     - `rejected` → if the harness can continue a worker, send the **same** implementer: "The reviewer sent it back: fix the latest round in `workflow/tasks/todo/<file>`.", then the **same** reviewer: "Re-review `workflow/tasks/to-review/<file>`; fix round." Otherwise start fresh workers with the prompts above: the task file carries everything. Repeat until `approved` or `blocked`.
     - `blocked` → as in step 4.
   - **batch** → commit now (step 7) and add the task to `pending`. `pending` reaches `N` → step 6.
6. **Batch review** → one fresh reviewer worker: "Read and follow `.agents/skills/reviewer/SKILL.md` to review these tasks as one batch: <paths>." Rejected tasks go back to `todo/` with a `## Review` round and, having the lowest numbers, are fixed next (as fix rounds, reviewed now). Blocked ones go to `skipped`/`blocked`. Then one commit with only the task-file changes: `chore(workflow): review <NN, NN, …>`, body one line per verdict. Clear `pending`.
7. **Commit** (apply `commit-pr-conventions`):
   - Stage every changed path except the user's initial dirty paths and leftovers of blocked tasks. Always include this task's own file in its new folder, even when its spec was never committed (other untracked specs stay out).
   - Message: `<type>: <summary>` from the implementer report; a scope only for a clear area (`feat(auth): …`), never the slug. Last line: the trailer `Task: NN-slug` (the reviewer finds the change by it).
   - A hook fails → fix the cause, re-stage, commit again. Never `--no-verify`. Committing impossible → stop and report.
8. Collect reviewer `notes` and the manual tasks from the reports.

## Harness compatibility

In Codex, use the available subagent tool with a general-purpose worker and the
explicit skill-file prompts above. Skills are not registered agent types. In
harnesses with named agents, use the corresponding named agent.

If subagent tools are unavailable, read and execute the implementer skill
directly, then read the reviewer skill and perform the review as a separate pass.
Report that the review ran in the same session. Do not launch nested CLI sessions
to bypass the current harness's permissions.

When the subagent tool lets you choose a model or reasoning effort, use a fast
model with low effort for this orchestration loop, a capable model for the
implementation or execution workers, and the strongest available for review.

## Rules

- Sequential only: two agents must never touch the same files.
- Fresh workers per task when delegation is available; reuse one only for its own fix rounds.
- Task file and code changes belong to the implementer and reviewer skills, including when you execute those skills directly because delegation is unavailable.
- Keep your context small: use the reports, never paste logs or diffs.

## Final report

```
## Tasks: <n> done, <n> fixed after review, <n> blocked

| Task | Review | Outcome | Commit |
|------|--------|---------|--------|
| 03-add-login | now | approved after 1 fix round | abc1234 |
| 04-list-users | batch | approved | def5678 |

### Needs you
- `workflow/manual-tasks/05-create-db-user.md`: <what, where> (unblocks 06-connect-db)
- 07-slug blocked: <cause>; uncommitted changes: <paths or none>
- 08-slug waits for 07
- Reviewer notes worth a task: <note> (03-add-login)
- Your changes left untouched: <paths or none>
```

When something is blocked, end with: "Handle the items above and rerun the implementer-auto skill: a blocked task is retried once its cause is gone (or you delete its `## Blocked` section)."
