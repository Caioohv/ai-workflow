---
name: observability
description: >-
  Make a Node/TS service observable in production: what to log and at which
  level, correlation ids, liveness and readiness checks, RED metrics,
  OpenTelemetry tracing, error tracking with PII scrubbing, alerts on symptoms.
  Triggers: logging, log level, health check, metrics, tracing, Sentry,
  OpenTelemetry, monitoring, alert.
---

Decides what the service emits so a failure in production can be found and explained without a debugger. Logger wiring (pino setup, request logger middleware) comes from `nestjs-backend` or `express-backend`.

## Logs

- JSON to stdout, one event per line; the platform collects them. No log files, no `console.log` in app code.
- **Levels:**
  - `error`: needs a human (unhandled 5xx, a job that failed its last attempt, a broken invariant).
  - `warn`: degraded but handled (retry, fallback, rate limit hit).
  - `info`: request summaries and business events (order placed, user signed up).
  - `debug`: off in production.
- **Shape:** a constant message and the context as fields: `log.info({ orderId, total }, 'order placed')`, never values interpolated into the message.
- **Correlation:** every line carries the request id, plus the job id in workers and the trace id when tracing is on (pino `mixin`). Propagate the id into jobs and outbound calls.
- **Log an error once**, where it is handled (error middleware, filter, worker failure handler), never log-and-rethrow at each layer.
- **Never** secrets, tokens or full PII: `redact` paths, and `secure-coding` A09 lists what never goes in.

## Health

- **Liveness** (`/healthz`): the process answers; no dependency checks, or a database blip restarts every instance.
- **Readiness** (`/readyz`): checks the database and Redis with a short timeout (≤1s). It fails during startup and from the start of shutdown, so the load balancer drains first. Nest: `@nestjs/terminus`.
- Both are unauthenticated, outside rate limits and left out of request logs.

## Metrics

- **RED** per route: request rate, errors, duration as a histogram (p50, p95, p99).
- **Saturation** where work queues up: queue depth, age of the oldest waiting job, failed jobs, DB pool in use.
- A few business counters that show the product works (signups, orders, payments failed).
- Labels stay low-cardinality: the route template (`/users/:id`), method and status class. Never user ids or raw URLs.
- OpenTelemetry metrics, or `prom-client` behind an internal `/metrics` that isn't public.

## Tracing

- OpenTelemetry Node SDK with auto-instrumentations (http, express/nest, pg/prisma, ioredis), loaded before the app (`node --import ./otel.js`).
- W3C `traceparent` propagates to outbound HTTP and into job data, so one trace follows a request through its jobs.
- In production, sample a fraction of traces and keep every error.

## Errors and alerts

- Error tracking (Sentry or the platform's) on server and client, tagged with `release` and `environment`. `beforeSend` scrubs PII. Source maps are uploaded, never served.
- `unhandledRejection` and `uncaughtException`: log at `fatal`, report, exit non-zero, and let the supervisor restart.
- Alert on symptoms users feel: error rate, p95 latency, readiness failing, oldest job age. Don't alert on causes (CPU) unless they predict one of those. Each alert names what to check first.
- All of it configured through env (`LOG_LEVEL`, `OTEL_EXPORTER_OTLP_ENDPOINT`, `SENTRY_DSN`) and off without errors when unset in dev and test.

## Self-check

- [ ] Structured logs with request or job id; correct levels; errors logged once; secrets redacted.
- [ ] Liveness without dependencies; readiness checks them and fails on shutdown.
- [ ] RED metrics with low-cardinality labels; queue depth and age when there are jobs.
- [ ] Trace context reaches outbound calls and jobs; trace id in logs.
- [ ] Error tracking scrubs PII; alerts on symptoms.

## Out of scope

- pino/`nestjs-pino` setup, request logger and error filter wiring → `nestjs-backend` or `express-backend`.
- What must never be logged → `secure-coding`.
- Measuring and fixing slowness → `performance`.
- Job retries and dead letters → `background-jobs`.
- Env vars and config validation → `env-config`; container `HEALTHCHECK` → `docker-ci`.
