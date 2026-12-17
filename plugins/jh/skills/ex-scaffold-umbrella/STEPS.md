# Scaffolding Steps

All variables (`{APP_NAME}`, `{DB_PORT}`, etc.) must be substituted with values from the interview.

## Step 1: Create .tool-versions

```
erlang {ERLANG_VERSION}
elixir {ELIXIR_VERSION}
```

## Step 2: Scaffold the umbrella

```bash
mix new . --umbrella
cd apps && mix new domain
cd apps && mix phx.new web_app --no-dashboard --no-mailer
```

Include `--no-dashboard` and `--no-mailer` to keep it minimal. LiveDashboard is added back manually for dev routes only.

## Step 3: Docker Compose for PostgreSQL

Create `docker-compose.yml` at the project root:

```yaml
services:
  db:
    restart: always
    image: "postgres:{POSTGRES_VERSION}"
    environment:
      - "POSTGRES_USER=postgres"
      - "POSTGRES_PASSWORD=postgres"
    ports:
      - "{DB_PORT}:5432"
    volumes:
      - db-volume:/var/lib/postgresql/data/

volumes:
  db-volume:
```

## Step 4: Configure database connections

Update **all** database config (dev.exs, test.exs, and their .example counterparts) to use port `{DB_PORT}`:

```elixir
# Both Domain.Repo and WebApp.Repo in dev
config :domain, Domain.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: {DB_PORT},
  database: "{DB_NAME_DEV}",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

# Same for WebApp.Repo, pointing at the same database
config :web_app, WebApp.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: {DB_PORT},
  database: "{DB_NAME_DEV}",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10
```

Test config should use `{DB_NAME_TEST}` with `Ecto.Adapters.SQL.Sandbox` pool and partition support via `MIX_TEST_PARTITION` env var.

## Step 5: Make `web_app` depend on `domain`

In `apps/web_app/mix.exs`, add `{:domain, in_umbrella: true}` to deps.

## Step 6: Domain app setup

- `Domain.Repo` — `use Ecto.Repo, otp_app: :domain, adapter: Ecto.Adapters.Postgres`
- `Domain.Application` — start `Domain.Repo` as a child
- Register ecto_repos in config: `config :domain, ecto_repos: [Domain.Repo]`

## Step 7: Replace DaisyUI with Petal Components

Phoenix 1.8 ships with DaisyUI. Replace it:

1. Add `{:petal_components, "~> 3.0"}` to `web_app/mix.exs` deps
2. Delete `assets/vendor/daisyui.js` and `assets/vendor/daisyui-theme.js`
3. In `web_app_web.ex`, add `use PetalComponents` to the `html_helpers` quote block
4. Configure Petal to use LiveView JS (not Alpine): `config :petal_components, :default_js_lib, "live_view_js"` in `config.exs`
5. Create `assets/css/colors.css` with `@theme inline` mapping Petal semantic colors to Tailwind palettes:
   - primary -> blue, secondary -> pink, success -> green, danger -> red, warning -> yellow, info -> sky, gray -> slate
6. Update `assets/css/app.css`:
   - Add `@source "../../../../deps/petal_components/**/*.*ex";`
   - Add `@import "./colors.css";`
   - Add `@import "../../../../deps/petal_components/assets/default.css";`
   - Add `@custom-variant dark (&:is(.dark *));` (force class-based dark mode so OS dark mode doesn't affect Petal)
   - Remove all DaisyUI `@plugin` entries
7. Simplify `core_components.ex` — remove components that Petal provides (buttons, modals, tables, inputs). Keep only: `flash/1`, `header/1`, `list/1`, `error/1`, and the `show/2`/`hide/2` JS helpers.
8. Import `PetalComponents.Icon` in `core_components.ex`
9. Add Petal form control overrides to the bottom of `assets/css/app.css` for flat design with visible borders and consistent padding. See [PETAL_OVERRIDES.md](PETAL_OVERRIDES.md) for the full CSS.

## Step 8: Simplify the home page

Replace the Phoenix-generated home page content with:

```heex
<Layouts.flash_group flash={@flash} />
<div class="px-4 py-10 sm:px-6 sm:py-28 lg:px-8 xl:px-28 xl:py-32">
  <div class="mx-auto max-w-xl lg:mx-0">
    <h1 class="text-2xl font-semibold text-zinc-900">
      {APP_TITLE}
    </h1>
    <p class="mt-4 text-base leading-7 text-zinc-600">
      {APP_SUBTITLE}
    </p>
  </div>
</div>
```

Update `root.html.heex`:
- Set `<.live_title>` default to `"{APP_TITLE}"` with suffix `" · {APP_SUBTITLE}"`

## Step 9: Clear generated READMEs

Empty out the contents of all generated README.md files (root, apps/domain, apps/web_app), keeping only the title line (`# {APP_NAME}`).

## Step 10: Create .gitignore and .envrc.example

Ensure these are gitignored:
- `/_build`, `/cover`, `/deps`, `/doc`, `*.ez`, `*.beam`, `erl_crash.dump`
- `config/dev.exs`, `config/test.exs` (use .example files instead)
- `/**/dev.exs`, `/**/test.exs`
- `.elixir_ls/`, `.env`, `.env.local`, `.env.*.local`, `.envrc`
- `tmp`, `.DS_Store`

Create an empty `.envrc.example` at the umbrella root and commit it; it lists the environment variables the app needs (`export KEY=value` lines, added as the app gains secrets). Copy it to `.envrc` for local use (`cp .envrc.example .envrc`). `.envrc` itself is gitignored, since it holds the real values. `bin/apply-example-files` only covers `config/` and the apps, so the root `.envrc` is copied by hand.

## Step 11: Install bin/ convenience scripts

Create all scripts from [SCRIPTS.md](SCRIPTS.md). All scripts should be executable (`chmod +x`).

## Step 12: Add JASE dependency

Add `{:jase, "~> 1.0"}` to `apps/domain/mix.exs` deps. JASE provides `use JASE.Context` for consistent Ecto context module structure.

**Note:** JASE depends on `timex`, which requires `gettext ~> 0.26`. Phoenix 1.8 uses `gettext ~> 1.0`. Add a gettext override to the **root** `mix.exs` **and to each app's** `mix.exs` (`apps/domain` and `apps/web_app`; in `web_app`, replace the `{:gettext, "~> 1.0"}` that `phx.new` generated):

```elixir
# Override: timex (via jase) requires ~> 0.26. Remove when jase updates timex's gettext spec.
{:gettext, "~> 1.0", override: true},
```

A root-only override is not enough: mix run from inside an app reads only that app's `mix.exs`, so `cd apps/domain && mix ecto.migrate` fails with `the dependency does not match the requirement "~> 0.26"`. That breaks `bin/create-dbs`, `bin/migrate` and `bin/seed` (and with them `bin/start`), which all `cd apps/<app>` before running mix.

Run `mix deps.get` to install, then confirm from inside the app: `cd apps/domain && mix compile`.

## Step 13: Add excoveralls for test coverage

Add `{:excoveralls, "~> 0.18", only: :test}` to the **root** `mix.exs` deps.

Configure the root `mix.exs` project:

```elixir
def project do
  [
    apps_path: "apps",
    version: "0.1.0",
    start_permanent: Mix.env() == :prod,
    deps: deps(),
    aliases: aliases(),
    listeners: listeners(Mix.env()),
    test_coverage: [tool: ExCoveralls]
  ]
end

def cli do
  [
    preferred_envs: [
      coveralls: :test,
      "coveralls.detail": :test,
      "coveralls.post": :test,
      "coveralls.html": :test,
      "coveralls.json": :test
    ]
  ]
end
```

**Important — Elixir 1.20+:** Use `def cli` with `preferred_envs` instead of `preferred_cli_env` in `project/0` (deprecated in 1.20).

Add `test_coverage` to **each app's** `mix.exs` `project/0`:

```elixir
test_coverage: [tool: ExCoveralls, summary: [threshold: 0]],
```

Create `coveralls.json` at the **umbrella root**:

```json
{
  "treat_no_relevant_lines_as_covered": true,
  "output_dir": "cover",
  "coverage_options": {
    "minimum_coverage": 0
  },
  "skip_files": [
    "^apps/.*/priv/",
    "^apps/.*/test/support/"
  ]
}
```

Add `cover/` to `.gitignore`.

## Step 15: Set up environment config for seeds

Add `config :domain, :env` to each environment config file:

- `config/dev.exs` and `config/dev.exs.example`: `config :domain, :env, :dev`
- `config/test.exs` and `config/test.exs.example`: `config :domain, :env, :test`
- `config/prod.exs`: `config :domain, :env, :prod`

Place this line near the top of each file, after `import Config`.

## Step 16: Create versioned DB seeding system

### Migration

Generate with `mix ecto.gen.migration create_seed_versions` (run from umbrella root with `--migrations-path apps/domain/priv/repo/migrations`):

```elixir
defmodule Domain.Repo.Migrations.CreateSeedVersions do
  use Ecto.Migration

  def change do
    create table(:seed_versions) do
      add :version, :string, null: false
      add :executed_at, :utc_datetime, null: false
    end

    create unique_index(:seed_versions, [:version])
  end
end
```

### `apps/domain/lib/domain/seeds/seed_version.ex`

```elixir
defmodule Domain.Seeds.SeedVersion do
  use Ecto.Schema
  import Ecto.Changeset

  @timestamps_opts [inserted_at: false, updated_at: false]

  schema "seed_versions" do
    field :version, :string
    field :executed_at, :utc_datetime
  end

  def changeset(seed_version, attrs) do
    seed_version
    |> cast(attrs, [:version, :executed_at])
    |> validate_required([:version, :executed_at])
    |> unique_constraint(:version)
  end
end
```

### `apps/domain/lib/domain/seeds/dev.ex`

```elixir
defmodule Domain.Seeds.Dev do
  require Logger

  alias Domain.Repo
  alias Domain.Seeds.SeedVersion

  def run do
    Logger.info("Running dev seeds...")
    # Seeds added here as:
    # run_seed("20260214120000", &create_initial_organization/0)
    _ = &run_seed/2
  end

  defp run_seed(version, seed_func) do
    case Repo.get_by(SeedVersion, version: version) do
      nil ->
        Logger.info("Executing seed version #{version}")

        Repo.transaction(fn ->
          seed_func.()

          %SeedVersion{
            version: version,
            executed_at: DateTime.truncate(DateTime.utc_now(), :second)
          }
          |> Repo.insert!()
        end)
        |> case do
          {:ok, _} -> Logger.info("Seed version #{version} completed")
          {:error, reason} -> raise "Seed version #{version} failed: #{inspect(reason)}"
        end

      _existing ->
        Logger.info("Seed version #{version} already executed, skipping")
    end
  end
end
```

### `apps/domain/lib/domain/seeds/prod.ex`

Same structure as `dev.ex` — replace `Domain.Seeds.Dev` with `Domain.Seeds.Prod` and the log message with `"Running prod seeds..."`.

### `apps/domain/priv/repo/seeds.exs`

```elixir
defmodule SeedRunner do
  def run_for_env do
    case Application.get_env(:domain, :env) do
      :prod -> Domain.Seeds.Prod.run()
      :dev -> Domain.Seeds.Dev.run()
      _ -> :ok
    end
  end
end

if Application.get_env(:domain, :env) in [:prod, :dev] do
  SeedRunner.run_for_env()
end
```

Run `mix ecto.migrate` then `mix run apps/domain/priv/repo/seeds.exs` to verify.

## Step 17: Create example config files

Run `bin/capture-example-files` (or manually copy) to create:
- `config/dev.exs.example`
- `config/test.exs.example`

These are committed to git and serve as templates for new developers.

## Step 18: Verify everything works

```bash
bin/start
```

This should:
1. Start the PostgreSQL Docker container on port `{DB_PORT}`
2. Compile the project
3. Wait for the database to be ready
4. Create the dev database (`{DB_NAME_DEV}`)
5. Run migrations
6. Run seeds
7. Start Phoenix on `http://localhost:4000`

The home page should display `{APP_TITLE}` and `{APP_SUBTITLE}` with Petal Components and Tailwind CSS rendering correctly.
