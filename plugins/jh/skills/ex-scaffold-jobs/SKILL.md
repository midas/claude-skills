---
name: ex-scaffold-jobs
description: Add Oban background jobs and a typed event bus to an Elixir/Phoenix umbrella — the workers app, Oban queues and Cron, EventBus with Oban/Test adapters, and per-job scope attribution. Use when the user wants background jobs, Oban, an event bus, async side effects, scheduled work, or mentions "workers app". Accepts optional arg "afk" for unattended mode.
---

# Scaffold Oban and the Event Bus

Adds the background half of the house architecture: a `workers` umbrella app running Oban, and a typed event bus so contexts announce facts instead of performing side effects inline.

## Prerequisites

- Umbrella scaffolded per `jh:ex-scaffold-umbrella` (`apps/domain`, `apps/web_app`)
- Identity in place per `jh:ex-scaffold-auth` — specifically a `Scope` module with `system/0` and `with_source/2`. `Workers.Job` depends on both. If the project's Scope has neither, add them first or the attribution half of this skill has nothing to attach to.
- Migrations live in `apps/domain/priv/repo/migrations/`
- Docker Postgres running

If any prerequisite is missing, stop and tell the user.

## Execution Mode

- **`hitl`** (default) — confirm before each phase
- **`afk`** — run all phases without stopping

## Phase 1: Interview

Ask one group at a time.

### Group 1: Confirm existing variables

Auto-detect and present for confirmation: `DOMAIN_MODULE` (e.g. `Domain`), `WEB_MODULE`, `APP_NAME`, and the **tenant column** the project's `ScopedRepo` enforces (e.g. `band_id`, `tenant_id`) — jobs must know what they cannot assume.

### Group 2: Queues

1. **QUEUES** — name and concurrency for each. Default: `[default: 5, mailers: 5]`. Push for a *reason* per queue, not just a number: a queue exists to stop one slow provider starving unrelated work, and the concurrency is often the pacing (an API with a credit ceiling wants `1`).
2. **TIMEZONE** — for `Oban.Plugins.Cron`. A real zone, not `Etc/UTC`, unless the app genuinely has no human-facing schedule.
3. **PRUNER_MAX_AGE** — how long finished jobs are kept. Default 60 days (`5_184_000`). Ask what the app will want to *ask* of job history; a day of retention makes any "when did this last run" screen a screen that lies.

### Group 3: First event

4. **FIRST_EVENT** — the event to wire end to end. **Insist on one.** A bus with no event is dead code that will rot before its first use, and the first event is what proves the whole path. The best candidate is usually an email a context currently sends inline.

## Phase 2: The workers app (Steps 1–4)

Creates the app, Oban, and the job base module.

**Steps:** 1 (`mix new workers --sup` + mix.exs), 2 (`Workers.Repo`, `Workers.Application`), 3 (Oban config, queues, Pruner, Cron), 4 (`Workers.Job` with `scope/0`)

**Always required.**

## Phase 3: The event bus (Steps 5–8)

**Steps:** 5 (`SystemEvent` base macro + behaviour), 6 (`EventBus` with `emit/2` and `announce/2`), 7 (`ObanAdapter` with the `@handlers` registry), 8 (`TestAdapter`)

**Skippable** — Oban alone is useful if the app has only scheduled sweeps and no domain events. Skipping means contexts keep doing their own side effects, so say so plainly rather than letting it pass as a preference.

## Phase 4: Wiring (Steps 9–11)

**Steps:** 9 (Oban migration), 10 (`Oban.Job` into `ScopedRepo`'s exceptions; `Domain.JobQueue`/`Workers.JobQueue`), 11 (the first event, its worker, and retrofitting the context that was doing the work inline)

**Always required** — this is the phase that makes the previous two real.

## Phase 5: Tests (Step 12)

**Steps:** 12 (`Workers.DataCase`, `JobSourceTest`, event routing tests, event validation tests)

`JobSourceTest` is the one to insist on. It discovers every module under `Workers.Jobs` and asserts each one's scope names it, so attribution cannot be quietly skipped by a job nobody wrote a test for.

## Phase 6: Verify & Commit (Step 13)

**Verification checklist:**

- [ ] `mix compile --warnings-as-errors` passes
- [ ] `mix test` passes, and the workers suite passes **both alone and in the full run** (see GOTCHAS #1)
- [ ] `mix hex.audit` is clean (see GOTCHAS #2)
- [ ] App boots: `mix phx.server` with no errors, `oban_jobs` table reachable
- [ ] **End to end in dev, not just tests**: trigger the first event, then confirm an `oban_jobs` row exists, reached `state: "completed"`, and had the effect it should. Tests can pass while the real path is broken — see GOTCHAS #2.
- [ ] Every crontab entry has a comment saying what its interval buys
- [ ] `workers` is listed in the release's `applications:`

**Commit:** `[FEAT] Add workers app, Oban, and the event bus with its Oban adapter`

## Reference Files

- [STEPS.md](STEPS.md) — implementation for each step
- [GOTCHAS.md](GOTCHAS.md) — read before starting
