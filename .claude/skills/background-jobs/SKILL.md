---
name: background-jobs
description: >-
  Background work in Node/TS: queues and workers (BullMQ by default), scheduled
  jobs, idempotent handlers, attempts and dead letters, enqueue after commit
  (outbox), concurrency limits and graceful shutdown. Triggers: queue, job,
  worker, cron, schedule, send email later, process webhook, long-running task.
---

Work that shouldn't hold a request: slower than ~1s, calls a flaky third party (email, payments, image processing), fans out, or runs on a schedule. The request records intent and returns; a worker does the rest.

## Defaults

- **Stack:** BullMQ on Redis (`@nestjs/bullmq` in Nest). Postgres-only project with low volume → pg-boss or graphile-worker, no Redis. Never a loop that polls a table for work (`performance` ✘).
- **Process:** workers run from their own entrypoint (`src/worker.ts`), same codebase and use cases as the API, scaled separately. The handler is a thin adapter: read the payload, call one use case.
- **Payload:** ids and small values, never whole entities, secrets or files. The handler reloads current state, because the row may have changed since enqueue.
- **Idempotent handlers:** delivery is at least once, so every handler must survive running twice.
  - Dedupe on enqueue with a deterministic `jobId` (`send-welcome-${userId}`; no `:` in custom ids).
  - In the handler, claim state atomically (`UPDATE … SET status = 'sending' WHERE id = $1 AND status = 'pending'`) or record processed keys under a unique constraint.
  - Pass an idempotency key to third parties that accept one (payments, email providers).
- **Attempts:** `attempts` with exponential backoff; the retry policy follows `performance` → Retries. Errors that can't succeed on retry (validation, 4xx, missing row) throw `UnrecoverableError` and fail at once.
- **Dead letters:** a job that exhausts its attempts stays in the failed set, logged at `error` with job name, id and cause, with a way to retry it by hand. Bound both sets: `removeOnComplete` and `removeOnFail` with age or count limits.
- **Limits:** explicit worker `concurrency`; a timeout (`AbortSignal`) on every outbound call in a handler; a `limiter` for third-party quotas.
- **Enqueue after commit:** a job enqueued inside a transaction can run for a row that rolls back, and a crash right after commit loses it.
  - Best-effort jobs (a welcome email) → enqueue after the commit returns.
  - Jobs that must not be lost (charging, provisioning) → transactional outbox: insert the outbox row in the same transaction; a relay enqueues pending rows and marks them sent.
- **Scheduling:** BullMQ job schedulers (`upsertJobScheduler`) or the queue library's cron, which run once across instances. Never `setInterval` or `node-cron` inside API instances: it runs once per instance. Schedules in UTC; decide explicitly whether a run missed during downtime catches up or is skipped.
- **Shutdown:** on `SIGTERM`, `await worker.close()` so in-flight jobs finish, then exit. Long jobs report progress and can resume from a checkpoint.

```ts
// queues/email.queue.ts
export const emailQueue = new Queue<{ userId: string }>('email', {
  connection,
  defaultJobOptions: {
    attempts: 5,
    backoff: { type: 'exponential', delay: 2_000 },
    removeOnComplete: { age: 86_400, count: 1_000 },
    removeOnFail: { age: 7 * 86_400 },
  },
})
await emailQueue.add('send-welcome', { userId }, { jobId: `send-welcome-${userId}` })

// worker.ts
const worker = new Worker('email', (job) => sendWelcome.execute(job.data.userId), { connection, concurrency: 10 })
process.on('SIGTERM', async () => { await worker.close(); process.exit(0) })
```

## Tests

- Test the handler's use case directly at unit or integration level (`test-strategy`); no queue needed.
- At most one integration test with a real Redis container for the wiring. Wait on the job's completion, never a fixed sleep.
- Idempotency: run the handler twice with the same payload and assert one side effect.

## Self-check

- [ ] Handler safe to run twice; dedupe key on enqueue when duplicates are possible.
- [ ] Payload holds ids, not entities or secrets.
- [ ] Attempts, backoff and unrecoverable errors set; failed jobs bounded, logged and retryable.
- [ ] Outbound calls in handlers have timeouts; concurrency explicit.
- [ ] Enqueue after commit, or an outbox when the job must not be lost.
- [ ] Schedules run once across instances; workers close gracefully.

## Out of scope

- Retry and backoff numbers for outbound calls, polling vs push → `performance`.
- The 202 response and the job-status endpoint contract → `api-design`.
- Outbox table, migrations and transactions → `database-persistence`.
- Logs, metrics and alerts for queues → `observability`.
- Redis and worker containers → `docker-ci`; `REDIS_URL` and other config → `env-config`.
