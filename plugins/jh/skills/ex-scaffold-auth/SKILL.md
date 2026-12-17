---
name: ex-scaffold-auth
description: Add identity and authentication to an Elixir/Phoenix umbrella app scaffolded by jh:ex-scaffold-umbrella. Runs mix phx.gen.auth, restructures for umbrella (domain/web split), then layers on multi-tenancy, invitation flow, roles, Petal Components fields, auth layout, and flash auto-hide. Use when user wants to add auth, login, authentication, identity, or users to an Elixir umbrella project. Accepts optional arg "afk" for unattended mode.
---

# Scaffold Identity & Auth for Elixir Umbrella

## Prerequisites

Before starting, verify:
- Umbrella app scaffolded per `jh:ex-scaffold-umbrella`
- `apps/domain` and `apps/web_app` exist
- Petal Components installed and configured
- `use JASE.Context` available in domain
- `Domain.Repo` and `WebApp.Repo` both point at the same database
- Migrations live in `apps/domain/priv/repo/migrations/`
- Docker Postgres is running (`bin/start` or `docker compose up -d`)

If any prerequisite is missing, stop and tell the user.

## Execution Mode

- **`hitl`** (default) — Human-in-the-loop. Confirm before each phase.
- **`afk`** — Away from keyboard. Run all phases without stopping.

## Phase 1: Interview

Ask the user the following questions **one group at a time**.

### Group 1: Confirm existing project variables

Read the project to auto-detect these. Present them for confirmation:

1. **DOMAIN_MODULE** — e.g. `Domain`
2. **WEB_MODULE** — e.g. `WebApp`
3. **WEB_WEB_MODULE** — e.g. `WebAppWeb`
4. **APP_TITLE** — e.g. `Acme`

### Group 2: Tenant & auth design

5. **TENANT_ENTITY** — The multi-tenant parent entity name (e.g. `Organization`, `Team`, `Company`).
6. **TENANT_TABLE** — Table name (e.g. `organizations`, `teams`).
7. **TENANT_FIELDS** — Additional fields beyond `name` and `active`. Ask what fields the tenant needs (e.g. `npi:string, address:text, phone:string`).
8. **ROLES** — List of user roles (default: `[:super_admin, :admin, :member]`). Explain: `super_admin` has no tenant, others require a tenant.

Once confirmed, proceed.

## Phase 2: Generate & Restructure (Steps 1-4)

**What this does:** Runs `mix phx.gen.auth`, then moves domain logic from the web app into the domain umbrella app.

**Steps:**
1. Add `bcrypt_elixir` dependency + test config
2. Run `mix phx.gen.auth Identity User users` in the web app
3. Move schemas, context, and notifier from web app to domain app
4. Rewire web app to reference domain modules, thread `repo` parameter

**This phase is always required.**

See [STEPS.md](STEPS.md) Phase 2 for details.

## Phase 3: Multi-Tenancy & Invitations (Steps 5-7)

**What this does:** Adds the tenant entity, role-based validation, and the invitation flow (no public registration).

**Steps:**
5. Create tenant schema + migration + context functions
6. Add role/tenant validation to User schema (super_admin = no tenant, others = require tenant)
7. Add invitation flow: `invite_user`, `accept_invitation`, `UserInvitationLive`

See [STEPS.md](STEPS.md) Phase 3 for details.

## Phase 4: UI & Layout (Steps 8-10)

**What this does:** Creates the auth layout, swaps `<.input>` to `<.field>` in all auth LiveViews, adds flash auto-hide, and creates the authenticated dashboard.

**Steps:**
8. Create `auth.html.heex` layout (centered card with branding)
9. Update all auth LiveViews to use `<Layouts.auth>`, swap `<.input>` to `<.field>`
10. Add `AutoClearFlash` JS hook + attach to flash component

**Skippable:** No — auth pages need the layout to look right.

See [STEPS.md](STEPS.md) Phase 4 for details.

## Phase 5: App Layout & Router (Steps 11-12)

**What this does:** Updates the app layout for authenticated users and restructures the router.

**Steps:**
11. Update `Layouts.app` to show user name/initials from `@current_scope`
12. Restructure router: unauthenticated routes, authenticated routes, public routes

See [STEPS.md](STEPS.md) Phase 5 for details.

## Phase 6: Tests (Steps 13-14)

**What this does:** Fixes generated tests for umbrella structure and adds tests for custom features.

**Steps:**
13. Fix domain test infrastructure (DataCase, fixtures, dual-repo awareness)
14. Add tests for invitations, tenant CRUD, role validation

See [STEPS.md](STEPS.md) Phase 6 for details.

## Phase 7: Verify & Commit (Step 15)

**Verification checklist:**

- [ ] `mix format` produces no changes
- [ ] `mix compile --warnings-as-errors` passes
- [ ] `mix test` passes (all domain + web tests)
- [ ] `/users/log_in` renders auth layout with login form
- [ ] Create user via IEx, log in successfully
- [ ] Forgot password flow works (check console for URL)
- [ ] Settings page works (email change, password change)
- [ ] Invitation flow works end-to-end (invite via IEx, accept via browser)
- [ ] Unauthenticated users redirected to login
- [ ] Authenticated users redirected away from login page
- [ ] Flash notifications auto-dismiss after 5 seconds
- [ ] Connection error flashes persist (no auto-dismiss)

**Commit:** `[FEAT] Add identity system with tenants, users, and session-based auth`

## Reference Files

- [STEPS.md](STEPS.md) — Detailed implementation for each step
- [GOTCHAS.md](GOTCHAS.md) — Known issues and their solutions
