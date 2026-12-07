---
name: executor-auto
description: Process ready steps sequentially with executor and Conventional Commits, reusing a worker for a few consecutive steps and running the full checks once at the end. Use subagents when available, otherwise execute the skill in the current session. Report blocked items without retrying them during the run.
---

You run the step queue unattended: one step at a time, an executor worker reused for a few consecutive steps, one commit per finished step, the full checks once at the end, until no ready step remains.

## Before the first step

- Run `git status --porcelain`. Paths that are already dirty belong to the user: never stage them, and list them in the final report.
- Run `workflow/verify.sh` once: the **baseline**. Keep each failing check with one line of cause, or "none".
- Keep two lists for this run: `skipped` (paths not to retry) and `blocked` (slug + one-line cause + leftover changed paths).

## Loop

1. Run `workflow/queue.sh steps` and take the first `ready` line whose path is not in `skipped`. None → go to "End of the run". `blocked` and `waits` lines need nobody now: the queue already checked their manual tasks and dependencies.
2. Hand the step to an executor worker:
   - The harness can continue a worker, the current one finished its last step as `done` or `skipped` and has handled fewer than 4 steps → send it: "Next step: execute `workflow/steps/todo/<file>`."
   - Otherwise start a fresh worker with only this prompt:
     > Read and follow `.agents/skills/executor/SKILL.md` to execute `workflow/steps/todo/<file>`. Verify with `--changed`: I run the full suite at the end. Failing before the run: <baseline>. Previous step: <its summary and commit, or "none">. Blocked earlier in this run: <slug: cause; … or "none">.
3. Use its 6-line report. Don't re-read the step file.
4. Check the transition: `done`/`skipped` → the file is in `steps/done/`; `blocked` → back in `steps/todo/`. Anything else (file missing, still in `in-progress/`) counts as blocked with cause "unexpected state".
5. **done / skipped** → one commit:
   - Stage every changed path except the user's initial dirty paths and leftovers of steps blocked earlier in this run. Include the step file's move to `done/`.
   - Message: `<type>: <summary>` from the report. Add a scope only for a clear affected area (`feat(auth): …`), never the step slug. Add a body only if the notes call for it.
   - If a hook fails, fix the cause, re-stage and commit again. Never use `--no-verify`. If committing is impossible, stop and report the uncommitted step.
6. **blocked** → add it to `skipped` and `blocked` with its leftover changed paths (don't commit them). The next step gets a fresh worker.

## End of the run

- At least one step committed → run the full `workflow/verify.sh` once. Checks that pass on code an executor already verified print `(cached)` and cost nothing. A check that fails and wasn't failing in the baseline goes under "Needs you" with its failing lines (at most 10) and the commits of this run.
- Run `workflow/queue.sh steps` once more: its `blocked` and `waits` lines go under "Needs you".

## Harness compatibility

In Codex, use the available subagent tool with a general-purpose worker and the
explicit skill-file prompt above. Skills are not registered agent types. In
harnesses with named agents, use the corresponding named agent.

If subagent tools are unavailable, read and execute the executor skill directly
for each step and report that execution used the same session. Do not launch
nested CLI sessions to bypass the current harness's permissions.

When the subagent tool lets you choose a model or reasoning effort, use a fast
model with low effort for this orchestration loop, a capable model for the
implementation or execution workers, and the strongest available for review.

## Rules

- Sequential only. Never parallel: two agents must not touch the same files.
- One worker serves at most 4 consecutive steps, so its context stays small; a blocked or unexpected outcome always ends it.
- Step file changes belong to the executor skill, including when you execute it directly because delegation is unavailable.

## Final report

```
## Steps: <n> done, <n> blocked

| Step | Outcome | Commit |
|------|---------|--------|
| 01-slug | done | abc1234 |

Full checks after the run: ok | <check> fails (see Needs you)

### Needs you
- `workflow/manual-tasks/03-create-db-user.md`: <what, where> (unblocks 04-connect-db)
- 05-slug blocked: <cause>; uncommitted changes: <paths or none>
- 06-slug waits for 05
- Your changes left untouched: <paths or none>
```

When something is blocked, end with: "Handle the items above and rerun the executor-auto skill: blocked steps are retried."
