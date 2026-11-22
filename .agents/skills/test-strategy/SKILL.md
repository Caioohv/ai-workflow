---
name: test-strategy
description: >-
  Decide what to test and at which level (unit, integration, contract, e2e,
  regression) for a change, derive cases from acceptance criteria, write a
  failing regression test before every bug fix, keep tests deterministic and
  judge test adequacy in review. Triggers: test plan, bug fix, regression, flaky
  test, coverage, e2e.
---

Framework-agnostic: what to test and where. Runner mechanics come from the stack's skill (`testing-jest` for Jest backends) or the project's existing tests: copy their location, naming and helpers before inventing new ones.

## Levels: pick the cheapest one that can fail for the right reason

| Level | Use for | Real | Doubled |
|---|---|---|---|
| **Unit** | pure logic: domain rules, calculations, parsing, mapping, state reducers, use-case orchestration | the code under test | ports with hand-written fakes; clock, ids, randomness |
| **Integration** | code that talks to something: repositories (test DB), HTTP routes (app booted), queues, file storage, framework wiring | the infrastructure, in a container or test instance | only third-party services outside your control |
| **Contract** | an API other teams or apps consume, or a third-party API you depend on | the schema (OpenAPI, Pact, Zod) | the other side |
| **Component** (UI) | a component's behavior: renders by state, user events, emitted events | DOM via Testing Library, queried by role/label/text | network (MSW or a fake), router |
| **E2E** | only the few journeys that make money or lose data: sign-up, login, checkout, the core flow | the whole app in a browser (Playwright) | external payment/email sandboxes |

Mostly unit and integration, a handful of e2e. Never cover in e2e what a unit or integration test can catch.

## Which tests a change needs

- **New behavior** → each acceptance criterion maps to at least one test at the lowest level that proves it. Then add the cases the AC implies: boundaries (0, 1, max, empty, too long), invalid input, the error path, authorization (owner vs other user), idempotency or duplicate submission when relevant.
- **Bug fix (regression)** → first write a test that reproduces the bug and fails, at the level where the bug lives. Then fix until it passes. Name it after the behavior, not the ticket. No reproduction possible → say why in the summary.
- **Refactor** → no new tests; existing ones must pass unchanged. A test that breaks on a pure refactor was testing implementation: rewrite it against behavior.
- **Schema or migration** → integration test for the new constraint or column; the migration runs up (and down, when the project supports it) on a test DB.
- **Endpoint** → integration: happy path, validation 400, unauthenticated 401, forbidden 403/404, not found, conflict when relevant. Security cases from `secure-coding`.
- **UI** → component tests for states (loading, empty, error, success) and the main interaction; e2e only if the journey is critical.
- **Config, scaffolding, copy, styling** → no tests; the build and lint are the check.

## Rules for every test

- **Behavior, not implementation:** assert on outputs, persisted state, responses, rendered text, emitted events. Never on private methods or call counts the result already proves.
- **One behavior per test,** named in the present tense ("rejects an empty order"), Arrange / Act / Assert visible.
- **Deterministic:** fixed clock and seeds, no real network, no `sleep`/fixed waits (wait for a condition, use fake timers), no dependency on test order or shared mutable state. Each test creates its own data (builders/factories with sensible defaults).
- **Fast:** unit suites run in seconds; integration shares one container per run and resets data per test (transaction rollback or truncate).
- **A flaky test is a bug:** fix the cause or quarantine it with a dated note in `workflow/project-memory.md`; never retry it into green.
- **Snapshots** only for small, stable output (a serialized error, a generated file); never as a substitute for deciding what matters.
- **Coverage is a signal, not a goal:** every changed line with logic is exercised; no tests written only to raise a percentage.

## While iterating

Run the narrowest check: `workflow/verify.sh test -- <test file>` or `workflow/verify.sh --changed test`. Run the full `workflow/verify.sh` once before handing back: it is the regression suite.

## Self-check (build) and review lens

- [ ] Every AC has a test at the right level; edge and error cases it implies are covered.
- [ ] A bug fix has a regression test that fails without the fix.
- [ ] Tests assert behavior and are deterministic (no sleeps, real clock, network or order dependency).
- [ ] New tests follow the project's existing location, naming and helpers.
- [ ] No e2e where a lower level would catch the same failure.

In review, a missing test for an AC with logic, or a fix without a regression test, is a rejection reason when the project has a test setup.

## Out of scope

- Jest mechanics, fakes and test layout for TS backends → `testing-jest`.
- Mandatory security test cases → `secure-coding`; load and performance tests → `performance`.
- CI pipeline that runs the suites → `docker-ci`.
