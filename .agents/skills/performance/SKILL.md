---
name: performance
description: >-
  Write fast code by default, optimize by measuring, or audit for performance:
  Web Vitals, bundle, render cost, event-loop blocking, I/O in loops, polling vs
  push, retries, caching, timeouts. Audit mode reports without changes.
  Triggers: slow, optimize, polling, setInterval, realtime, p95, memory leak.
---

Three modes: **build** (default: new code is efficient by default, then self-check), **optimize** (existing code is slow: measure first) and **audit** (report only, when asked to review/audit or by the `perf-scan` agent).

## Principles

1. **Do less:** don't fetch, compute, render or ship what the user doesn't need now.
2. **Push over pull:** react to events instead of asking repeatedly (see Polling).
3. **Bound everything:** time (timeouts), size (limits, pagination), concurrency (pools, `p-limit`), memory (TTL/LRU), retries (cap + backoff).
4. **Batch and parallelize independent I/O;** never one round trip per item.
5. **Simple first:** optimize beyond the defaults only when a number says so.

## Polling and realtime: decide in this order

1. **Is live data needed?** Refetch on navigation, user action or window focus often suffices.
2. **The server knows when it changes → push.** SSE for server→client (plain HTTP, auto-reconnect), WebSocket only for bidirectional or high-frequency traffic, webhooks between services, queue events or `LISTEN/NOTIFY` in the backend.
3. **Waiting for a job you started →** API answers `202` + job id; the result arrives by push, or the client polls the job's status endpoint with backoff (1s, 2s, 4s… cap 30s), a max total wait, and stops on a terminal state.
4. **Polling is unavoidable → one simple poller per resource:**
   - One owner (a query with `refetchInterval`, one composable or store); consumers subscribe. Never a timer per component.
   - The next request is scheduled after the previous one settles (`setTimeout` chain or the query lib), never `setInterval` around async work.
   - Pauses when the tab is hidden or offline; stops on unmount and on terminal state; aborts in-flight requests (`AbortController`).
   - Interval matches how fast the data really changes, with jitter; empty polls are cheap (`ETag` → `304`, or a `?since=` cursor).
   - The endpoint behind it is indexed, cached and rate-limited.
   - Never pollers that start other pollers, chained "poll A then poll B" flows, or worker loops polling a table when a queue exists. Collapse them into one event or one status endpoint.

## Retries

Retry only idempotent calls (or with an idempotency key), with exponential backoff + jitter, capped attempts and total time. Don't retry 4xx except 408/429 (honor `Retry-After`). One retry layer only: client + SDK + gateway each retrying multiplies load.

## Project defaults (not optional)

**Frontend** (targets p75 mobile: LCP ≤ 2.5s · INP ≤ 200ms · CLS ≤ 0.1)
- The LCP image is never lazy: `fetchpriority="high"`, sized `srcset`, AVIF/WebP (`@nuxt/image`/`next/image` when available).
- Every image/embed has `width`/`height` or `aspect-ratio`; skeletons match content size.
- Route-level code splitting; heavy below-the-fold components (charts, editors, maps) lazy-loaded.
- Check a dependency's gzipped cost before adding it; prefer native APIs and per-function imports.
- No fetch waterfalls: independent data loads in parallel at route level, not parent-then-child.
- Search-as-you-type is debounced (~300ms) and cancels the stale request.
- Lists over ~200 rows are virtualized or paginated server-side; list `key`s are stable ids.
- Fix re-renders at the source (state placement, store selectors) before adding `memo`/`useMemo`.

**Backend (Node)**
- No sync FS/crypto/`exec` or CPU-heavy loops on the request path; use a worker thread or a queue.
- No `await` in a loop over independent items: `Promise.all` with bounded fan-out, or one batched query (`IN`, DataLoader).
- Every list endpoint and query is paginated and selects only the needed columns.
- One shared client per DB/HTTP pool (keep-alive), never created per request.
- Timeouts on outbound HTTP and DB statements; body size limits.
- Large exports/files are streamed, not buffered in memory; responses compressed.
- Caches state what, where, TTL and **invalidation**; keys include every input that changes the result (tenant, locale, user).
- Slow side work (emails, images, reports) goes to background jobs and the API answers `202`.
- No unbounded in-memory maps; timers, listeners and subscriptions cleaned up.

## Anti-patterns ✘ (what audit mode greps for)

- **Polling:** `setInterval(` with `fetch`/`await` inside; `setInterval` without a matching `clearInterval` in cleanup; `while (true)` + sleep loops; `refetchInterval` on several queries for the same data; intervals under 1s; a poll started inside another poll's callback.
- **I/O in loops:** `await` inside `for`/`while` over items; `forEach(async`; `.map(async` without a concurrency bound over large inputs; sequential independent awaits; a query per row (N+1).
- **Unbounded:** `findMany()`/`find({})`/`SELECT *` without `limit`; loading everything then filtering in JS; `fetch`/`axios` without timeout or signal; retries without backoff or cap.
- **Blocking:** `readFileSync`, `execSync`, `*Sync` crypto, `JSON.parse`/`stringify` of large payloads on the request path.
- **Leaks:** module-level `Map`/arrays that only grow; `addEventListener`/`.on(` without removal; `new PrismaClient()`/`new Pool()` inside handlers.
- **Frontend:** whole-library imports (`import _ from 'lodash'`, `moment`); heavy components imported eagerly; lazy LCP image; images without dimensions; effects/watchers fetching on every keystroke; `index` as list key on reorderable lists.

## Optimize mode: measure, change one thing, measure again

1. State the target in user terms ("list LCP < 2.5s on mobile", "`GET /orders` p95 < 200ms at 50 rps").
2. Measure the baseline in prod-like conditions: prod build, throttled CPU/network, realistic data volume.
3. Profile to find the bottleneck; don't guess.
4. Fix the biggest cause, re-measure, stop at the target. Don't trade readability for gains nobody notices.
5. Write before/after numbers in the task/step summary. Record non-obvious findings in `workflow/project-memory.md`; budgets (e.g. max dependency size) via `adr-decisions`.

Tools: Lighthouse/PageSpeed (lab), `web-vitals` or RUM (field), DevTools Performance, bundle analyzer (`vite-bundle-visualizer`, `nuxi analyze`), React Profiler / Vue DevTools · `autocannon`/`k6` (load), `clinic flame` / `--cpu-prof` (CPU), heap snapshots (memory), `EXPLAIN ANALYZE`, request duration from the request-id logger.

## Build mode: self-check before handing back

- [ ] Nothing polls that could be pushed or fetched on demand; any remaining poller follows the poller rules.
- [ ] No I/O in loops; independent I/O runs in parallel and bounded.
- [ ] Every new list is paginated, every outbound call has a timeout, every retry is capped with backoff.
- [ ] Nothing blocks the event loop on the request path.
- [ ] Timers, listeners and subscriptions are cleaned up.
- [ ] The defaults above hold for the touched code.
- [ ] Any non-obvious optimization has a one-line comment with the measured reason.

## Audit mode: report, don't edit

1. Map the hot paths: high-traffic and list endpoints, jobs and workers, timers, polling/realtime code, the client entry and bundle config, `workflow/definition.md` for expected load and data volume.
2. Grep for every ✘ above and confirm each hit by reading the code around it. Measure cheaply when possible (prod build + bundle analyzer, `EXPLAIN` on suspect queries); never load-test a shared environment without asking.
3. Report only findings with evidence:

```
# Performance Audit — <scope>
Summary: N findings — High n, Medium n, Low n, Info n.

| # | Impact | Category | Location | Finding |
|---|--------|----------|----------|---------|

## [#1] High — I/O in loop (N+1)
Location: file:line
Evidence: <snippet>
Cost: <measured or estimated, e.g. "1 + 50 queries per page; estimated">
Fix: <what to change, not a diff>
```

Impact: `High` (grows with users or data, or visible to users: N+1 on a list, unbounded query, event-loop block, poll storm, LCP regression) · `Medium` (waste under load) · `Low` (hygiene) · `Info`. Mark each cost as measured or estimated. End with a "Clean / not observed" list of the categories checked, plus what to measure to confirm the estimates.

## Out of scope

- Indexes, query plans, N+1 fixes in the ORM, pooling config → `database-persistence`.
- Nuxt rendering modes, `routeRules`, payload trimming → `nuxt-4-dev`.
- Client cache `staleTime` and invalidation policy → `state-management`.
- Rate limiting and size limits as security controls → `secure-coding`.
- Async `202` + job resource contract, webhook design → `api-design`.
