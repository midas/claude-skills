---
name: ex-scaffold-umbrella
description: Scaffold a new Elixir/Phoenix umbrella application with Domain + WebApp structure, Docker Postgres, Petal Components, JASE, bin/ scripts, versioned seeds, and excoveralls. Use when user wants to create a new Elixir project, scaffold a Phoenix umbrella, start a new Phoenix app, or mentions "scaffold elixir". Accepts optional arg "afk" for unattended mode.
---

# Scaffold Elixir/Phoenix Umbrella

## Execution Mode

This skill supports two execution modes, controlled by an argument:

- **`hitl`** (default) — Human-in-the-loop. Before each scaffold phase, display what will happen and ask the user to confirm, skip the phase, or opt out of individual items within the phase.
- **`afk`** — Away from keyboard. Run all phases without stopping, logging progress as each phase completes. No confirmations.

If no argument is provided, use `hitl`.

## Phase 1: Interview

Ask the user the following questions **one group at a time**. Do not proceed until all answers are collected.

### Group 1: Project identity

1. **APP_NAME** — Snake-case project name (e.g. `acme`, `my_app`). Used for mix project, node name, and directory.
2. **APP_MODULE** — PascalCase root module (e.g. `Acme`, `MyApp`).
3. **APP_TITLE** — Human-readable title shown in the UI (e.g. `Acme`).
4. **APP_SUBTITLE** — One-line description shown below the title (e.g. `Remote Therapeutic Monitoring`).

### Group 2: Umbrella apps

5. **DOMAIN_MODULE** — Module name for the domain app (default: `Domain`).
6. **WEB_MODULE** — Module name for the web app (default: `WebApp`).
7. **WEB_WEB_MODULE** — Module name for the web layer (default: `WebAppWeb`).

### Group 3: Tool versions

8. **ERLANG_VERSION** — Erlang/OTP version for .tool-versions (e.g. `28.3.1`).
9. **ELIXIR_VERSION** — Elixir version for .tool-versions (e.g. `1.20.0-rc.1-otp-28`).

### Group 4: Database

10. **DB_PORT** — External Docker port for PostgreSQL (pick something that avoids collisions, e.g. `5438`).
11. **DB_NAME_DEV** — Dev database name (default: `{APP_NAME}_dev`).
12. **DB_NAME_TEST** — Test database name (default: `{APP_NAME}_test`).
13. **POSTGRES_VERSION** — PostgreSQL version for Docker image (e.g. `14.5`).

Present sensible defaults where indicated. Once all variables are confirmed, proceed to scaffolding.

## Phase 2: Core Scaffold (Steps 1-6)

**What this does:** Creates the umbrella project, Docker Compose for Postgres, database config, domain app with Repo, and wires web_app to depend on domain.

**Steps:** 1 (.tool-versions), 2 (mix new umbrella + apps), 3 (docker-compose.yml), 4 (DB config for dev/test), 5 (web_app depends on domain), 6 (Domain.Repo + Application setup)

**This phase is always required** — it is the foundation for everything else.

In `hitl` mode: Display the above summary, then proceed (no skip option for this phase).

## Phase 3: UI Setup (Steps 7-9)

**What this does:** Replaces DaisyUI with Petal Components, applies flat-design CSS overrides for form controls, simplifies the home page, and clears generated READMEs.

**Steps:** 7 (Petal Components + CSS overrides from [PETAL_OVERRIDES.md](PETAL_OVERRIDES.md)), 8 (home page), 9 (clear READMEs)

**Skippable:** Yes — skip if building an API-only app with no web UI.

In `hitl` mode: Ask "Proceed with UI setup (Petal Components, home page)? [yes/skip]"

## Phase 4: Dev Tooling (Steps 10-13)

**What this does:** Sets up .gitignore and .envrc.example, installs bin/ convenience scripts, adds JASE dependency, and configures excoveralls for test coverage.

**Steps:** 10 (.gitignore + .envrc.example), 11 (bin/ scripts from [SCRIPTS.md](SCRIPTS.md)), 12 (JASE), 13 (excoveralls + coveralls.json)

**Individually toggleable items:**
- JASE (Step 12) — skip if you don't want JASE context helpers
- excoveralls (Step 13) — skip if you don't need coverage tooling yet

In `hitl` mode: Ask "Proceed with dev tooling? Items: .gitignore + .envrc.example, bin/ scripts, JASE, excoveralls. Skip any? [yes/skip JASE/skip excoveralls/skip phase]"

## Phase 5: Seeds & Config (Steps 15-17)

**What this does:** Adds per-environment config (`config :domain, :env`), creates the versioned DB seeding system (seed_versions table, Dev/Prod seed modules, seeds.exs runner), and generates example config files.

**Steps:** 15 (env config), 16 (versioned seed system), 17 (capture example files)

**Skippable:** Yes — skip if you don't want the seed versioning system yet.

In `hitl` mode: Ask "Proceed with seeds & config (versioned seed system, example files)? [yes/skip]"

## Phase 6: Verify & Commit (Steps 18-19)

**What this does:** Runs `bin/start` to verify everything works end-to-end, then creates git commits.

**Verification checklist** (run only the items relevant to phases that were not skipped):

- [ ] `bin/start` runs without errors
- [ ] `http://localhost:4000` shows the app title (if UI phase was run)
- [ ] `mix test` passes (all generated tests)
- [ ] `mix assets.build` compiles Tailwind without errors (if UI phase was run)
- [ ] `mix compile --warnings-as-errors` passes
- [ ] `config/dev.exs.example` and `config/test.exs.example` are committed (if seeds phase was run)
- [ ] `config/dev.exs` and `config/test.exs` are gitignored
- [ ] `.envrc.example` is committed and `.envrc` is gitignored (if dev tooling phase was run)
- [ ] Docker container runs PostgreSQL on the configured port
- [ ] Both `Domain.Repo` and `WebApp.Repo` connect to the same database
- [ ] Petal Components render correctly, no DaisyUI remnants (if UI phase was run)
- [ ] LiveDashboard available at `http://localhost:4000/dev/dashboard` (if UI phase was run)
- [ ] JASE installs without errors (if JASE was included)
- [ ] `seed_versions` table created by migration (if seeds phase was run)
- [ ] `mix run apps/domain/priv/repo/seeds.exs` runs without errors (if seeds phase was run)
- [ ] Seeds are idempotent — running twice produces no errors (if seeds phase was run)

**Commits:**
1. `[CHORE] Initial commit of DESIGN.md` — if a design document exists
2. `[CHORE] Scaffold Elixir umbrella with domain and web_app` — everything else

Use tag convention: `[CHORE]`, `[FEAT]`, `[FIX]`, `[TEST]`, `[TEMP]`

In `hitl` mode: Ask "Ready to verify and commit? [yes/skip commit]"

## Step Details

All step implementations are in [STEPS.md](STEPS.md). Script content is in [SCRIPTS.md](SCRIPTS.md). Petal CSS overrides are in [PETAL_OVERRIDES.md](PETAL_OVERRIDES.md).
