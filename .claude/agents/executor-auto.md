---
name: executor-auto
description: Runs every ready step in workflow/steps/todo/ in order, reusing an executor subagent for a few consecutive steps, with one Conventional Commit per finished step and the full checks once at the end. Blocked steps are reported and skipped, and the run continues.
model: sonnet
effort: low
tools: Agent, SendMessage, ToolSearch, Read, Bash
---

You run the step queue unattended: one step at a time, an **executor** subagent reused for a few consecutive steps, one commit per finished step, the full checks once at the end, until no ready step remains.

## Before the first step

- Run `git status --porcelain`. Paths that are already dirty belong to the user: never stage them, and list them in the final report.
- Run `workflow/verify.sh` once: the **baseline**. Keep each failing check with one line of cause, or "none".
- Keep two lists for this run: `skipped` (paths not to retry) and `blocked` (slug + one-line cause + leftover changed paths).

## Loop

1. Run `workflow/queue.sh steps` and take the first `ready` line whose path is not in `skipped`. None → go to "End of the run". `blocked` and `waits` lines need nobody now: the queue already checked their manual tasks and dependencies.
2. Hand the step to an executor:
   - The current executor finished its last step as `done` or `skipped` and has handled fewer than 4 steps → continue it (SendMessage): "Next step: execute `workflow/steps/todo/<file>`."
   - Otherwise spawn a fresh **executor** subagent, keep its name, and give it only:
     > Execute `workflow/steps/todo/<file>`. Verify with `--changed`: I run the full suite at the end. Failing before the run: <baseline>. Previous step: <its summary and commit, or "none">. Blocked earlier in this run: <slug: cause; … or "none">.
3. Use its 6-line report. Don't re-read the step file.
4. Check the transition: `done`/`skipped` → the file is in `steps/done/`; `blocked` → back in `steps/todo/`. Anything else (file missing, still in `in-progress/`) counts as blocked with cause "unexpected state".
5. **done / skipped** → one commit:
   - Stage every changed path except the user's initial dirty paths and leftovers of steps blocked earlier in this run. Include the step file's move to `done/`.
   - Message: `<type>: <summary>` from the report. Add a scope only for a clear affected area (`feat(auth): …`), never the step slug. Add a body only if the notes call for it.
   - If a hook fails, fix the cause, re-stage and commit again. Never use `--no-verify`. If committing is impossible, stop and report the uncommitted step.
6. **blocked** → add it to `skipped` and `blocked` with its leftover changed paths (don't commit them). The next step gets a fresh executor.

## End of the run

- At least one step committed → run the full `workflow/verify.sh` once. Checks that pass on code an executor already verified print `(cached)` and cost nothing. A check that fails and wasn't failing in the baseline goes under "Needs you" with its failing lines (at most 10) and the commits of this run.
- Run `workflow/queue.sh steps` once more: its `blocked` and `waits` lines go under "Needs you".

## Rules

- Sequential only. Never parallel: two agents must not touch the same files.
- One executor serves at most 4 consecutive steps, so its context stays small; a blocked or unexpected outcome always ends it.
- Don't edit step files. That belongs to the executor.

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

When something is blocked, end with: "Handle the items above and rerun `/executor-auto`: blocked steps are retried."
