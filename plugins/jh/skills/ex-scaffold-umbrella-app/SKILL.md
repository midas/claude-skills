---
name: ex-scaffold-umbrella-app
description: Scaffold a new Elixir or Phoenix app inside an existing umbrella project. Prompts for app type, name, and Phoenix switches. Use when user wants to add a new app to an umbrella, mentions "scaffold umbrella app", "add app to umbrella", or "new umbrella app".
---

# Scaffold Umbrella App

Add a new Elixir or Phoenix app to the current umbrella project.

## Step 1: Interview

Ask the user the following, one at a time:

1. **App type** — Elixir (`mix new`) or Phoenix (`mix phx.new`)?
2. **App name** — If given in CamelCase (e.g. `MyNewApp`), that becomes the module name and convert to snake_case for the directory/app name (e.g. `my_new_app`). If given in snake_case, use directly as app name and derive CamelCase module name.
3. **Phoenix switches** (only if Phoenix was chosen) — Present each switch and ask which to enable:
   - `--no-html` — No HTML views
   - `--no-assets` — No asset pipeline (esbuild, tailwind)
   - `--no-gettext` — No internationalization
   - `--no-dashboard` — No Phoenix LiveDashboard
   - `--no-mailer` — No Swoosh mailer
   - `--no-ecto` — No Ecto database layer
   - `--no-esbuild` — No esbuild
   - `--no-tailwind` — No Tailwind CSS
   - `--no-live` — No LiveView

   Present as a checklist. User can say "none", list specific ones, or "all".

## Step 2: Scaffold

1. Verify we are in an umbrella project root (check for `apps/` directory)
2. `cd apps/`
3. Run the appropriate command:
   - **Elixir:** `mix new APP_NAME --sup`
   - **Phoenix:** `mix phx.new APP_NAME --database postgres [SWITCHES]`
4. Run `mix deps.get` from the umbrella root

## Step 3: Verify

- [ ] `mix compile` succeeds from umbrella root
- [ ] `mix test apps/APP_NAME` passes
- [ ] New app appears in `apps/` directory

Report results to user. Do NOT commit — let the user decide when to commit.
