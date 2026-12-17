# Implementation Steps

Substitute `{DOMAIN_MODULE}`, `{APP_NAME}`, `{TENANT_COLUMN}`, `{QUEUES}`, `{TIMEZONE}` from the interview.

**Review [GOTCHAS.md](GOTCHAS.md) first.** Several steps exist only because of one.

---

## Phase 2: The workers app

### Step 1: Create the app

```bash
cd apps && mix new workers --sup
```

Then replace `apps/workers/mix.exs`'s generated body with umbrella paths plus:

```elixir
elixirc_paths: elixirc_paths(Mix.env()),
test_coverage: [tool: ExCoveralls, summary: [threshold: 0]]
```

```elixir
defp elixirc_paths(:test), do: ["lib", "test/support"]
defp elixirc_paths(_), do: ["lib"]

defp deps do
  [
    {:ecto_sql, "~> 3.13"},
    {:postgrex, ">= 0.0.0"},
    {:oban, "~> 2.20"},
    # Cron reads its `timezone` through Elixir's time zone database, and the
    # standard library ships only a UTC stub. `tz` rather than `tzdata`:
    # tzdata depends on hackney ~> 1.17. See GOTCHAS #2.
    {:tz, "~> 0.28"},
    {:domain, in_umbrella: true}
  ]
end
```

Nothing should depend on `workers`. The dependency points at whoever initiates the call, and `domain` reaches it by message.

### Step 2: Repo and Application

`Workers.Repo` is a **plain `Ecto.Repo`**, not the project's `ScopedRepo` — Oban's tables have no tenant column (GOTCHAS #6). Say that in the moduledoc; it looks like an oversight otherwise.

`Workers.Application`:

```elixir
def start(_type, _args) do
  put_time_zone_database()
  oban_config = apply_queue_overrides(Application.fetch_env!(:workers, Oban))

  children = [Workers.Repo, {Oban, oban_config}, Workers.JobQueue]
  Supervisor.start_link(children, strategy: :one_for_one, name: Workers.Supervisor)
end

defp put_time_zone_database do
  Calendar.put_time_zone_database(Tz.TimeZoneDatabase)
end
```

Set the timezone database **here, not in `config/config.exs`**: that file is read by every app in the umbrella, and one that has never depended on `tz` would raise the first time it added a second to a timestamp. This is a statement the app makes at boot, not a fact about the umbrella's compilation.

`apply_queue_overrides/1` merges `OBAN_QUEUES="mailers:10,default:20"` over the compiled queues. Keep it **public** — it is why the config file and the running node can disagree, so anything reporting on a queue must read `Oban.config/0`, not `Application.get_env/3`.

### Step 3: Oban config

```elixir
config :workers,
  ecto_repos: [Workers.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

config :workers, Oban,
  repo: Workers.Repo,
  queues: {QUEUES},
  plugins: [
    {Oban.Plugins.Pruner, max_age: {PRUNER_MAX_AGE}},
    {Oban.Plugins.Cron, timezone: "{TIMEZONE}", crontab: []}
  ]
```

Every queue gets a comment saying **why it is separate and why that concurrency**. A queue exists so one slow provider cannot starve unrelated work; the number is often the pacing rather than a performance guess.

Test config:

```elixir
config :workers, Oban, testing: :manual
config :domain, :event_bus_adapter, {DOMAIN_MODULE}.EventBus.TestAdapter
config :domain, :job_queue, :test
```

Add `Workers.Repo` to dev/test/runtime DB config with the pool sizes from GOTCHAS #1, and raise `max_connections` in `docker-compose.yml`.

### Step 4: `Workers.Job`

The reason this skill is worth having. A `__using__` macro wrapping `Oban.Worker` and adding `scope/0`:

```elixir
defmacro __using__(opts) do
  quote do
    use Oban.Worker, unquote(opts)

    def scope do
      {DOMAIN_MODULE}.Identity.Scope.with_source(
        {DOMAIN_MODULE}.Identity.Scope.system(),
        "oban:" <> inspect(__MODULE__)
      )
    end
  end
end
```

A job has no user, so a system scope is right — but "the system" will be a dozen workers, and an audit row saying only that nobody human did this leaves a reader knowing a change was automatic without knowing *what* automated it. Defining `scope/0` here is what makes the attribution hard to lose: a job reaching for the obvious `scope()` gets its name attached.

State in the moduledoc that **the scope carries no tenant**. A job gets ids, not a session, so `{TENANT_COLUMN}` scope is re-derived inside `perform/1` — which also stops a job acting on a tenant the person who queued it has since left.

---

## Phase 3: The event bus

### Step 5: `SystemEvent` base macro

`{DOMAIN_MODULE}.SystemEvent` — **not `Event`** (GOTCHAS #10). A `__using__` macro taking `topic:` and `attrs:` that:

- `defstruct`s the declared attrs plus `event_id`, `emitted_at`, `correlation_id`, `source`
- derives `Jason.Encoder` over exactly those keys — an Oban arg is JSON
- builds a `{struct, types}` Ecto changeset in `new/1`, stamps the metadata, runs an overridable `validate/1`, and returns `{:ok, struct}` or `{:error, changeset}`
- exposes `topic/0` and `types/0`

Validating at construction matters because the handler runs in another process, minutes later, out of a database row, and has nothing useful to do with a malformed event.

Plus `{DOMAIN_MODULE}.SystemEvent.Behaviour` with `new/1`, `topic/0`, `types/0`.

### Step 6: `EventBus`

Two functions, and the difference between them is the whole design:

- **`emit/2`** returns the adapter's result. For callers who can act on a failure.
- **`announce/2`** always returns `:ok`, logging failures at error level, and `rescue`s an adapter that raises. For after a write has committed — which is nearly everywhere.

Write the reasoning into `announce/2`'s docstring, including that it is a **known gap** (GOTCHAS #8). Adapter comes from `Application.get_env(:domain, :event_bus_adapter, ...ObanAdapter)`.

### Step 7: `ObanAdapter`

A `@handlers` map from event module to `{worker, opts}` or a list for fan-out. Read it through a private `handlers/0` calling `Application.get_env(:domain, :event_handlers, @handlers)` so a test can substitute one and the type checker does not fold the literal away.

Worker modules live in `workers`, which depends on `domain`, so they can only be **names** here — the dispatch is `worker.new/2` on a value. Say so in a comment; it looks like a missing alias otherwise.

`build_job_args/1` puts `topic` in and stringifies keys, flattening `DateTime`/`Date` to ISO 8601. An unregistered event returns `{:error, :no_worker_registered}` and logs — not delivered, but not silent either.

### Step 8: `TestAdapter`

Sends `{:event_emitted, event}` to the **test process** found via `$callers` (GOTCHAS #4). The moduledoc should explain why, because `self()` looks obviously correct.

---

## Phase 4: Wiring

### Step 9: Oban migration

```bash
mix ecto.gen.migration add_oban_jobs_table --migrations-path apps/domain/priv/repo/migrations
```

```elixir
def up, do: Oban.Migration.up()
def down, do: Oban.Migration.down(version: 1)
```

It lives in `domain` because that is the repo that runs migrations; `Workers.Repo` points at the same database and owns none. `version: 1` on the way down leaves the enum in place.

### Step 10: Exceptions and `JobQueue`

Add `Oban.Job` to `ScopedRepo`'s `@scoping_exceptions` (GOTCHAS #6).

`{DOMAIN_MODULE}.JobQueue` for work somebody *asks for*, as opposed to events, which announce what happened. It calls `GenServer.call(:workers_job_queue, {:enqueue, type, args, opts})`, or in test sends `{:job_enqueued, ...}` to the test process via `$callers`. `Workers.JobQueue` is the GenServer receiving it, with a `handle_call` clause per job type and a catch-all that logs and returns `{:error, {:unknown_job_type, type}}`.

The GenServer exists so `domain` can queue work without a compile-time dependency on an app that depends on it.

### Step 11: The first event

1. `{DOMAIN_MODULE}.Events.{FirstEvent}` carrying **ids only** (GOTCHAS #7)
2. `Workers.Jobs.{Handler}` with `use Workers.Job`, and a moduledoc that says explicitly **which failures are worth another attempt**: `{:cancel, reason}` for what a retry cannot fix, `raise` for anything transient
3. Register it in `ObanAdapter`'s `@handlers`
4. **Retrofit the context** that was doing this inline: it writes, then `announce`s

Step 4 is the point of the whole exercise. If the context was passing a `url_builder_fun` so it could send a link, that argument goes away and a new domain function mints the credential at send time — so update its callers, fixtures, and tests.

---

## Phase 5: Tests

### Step 12

- **`Workers.DataCase`** — checks out `{DOMAIN_MODULE}.Repo` (GOTCHAS #5), with a moduledoc saying why, because it reads as a mistake.
- **`Workers.JobSourceTest`** — discovers every module under `Workers.Jobs` via `:application.get_key(:workers, :modules)`, filters through `Code.ensure_loaded?/1` (GOTCHAS #3), and asserts each defines `scope/0`, that its source names the module, and that it carries no user and no tenant. This is what makes attribution unskippable.
- **`Workers.EventRoutingTest`** — in the workers app, checking out `Workers.Repo`: a registered event becomes a job on its declared queue with JSON-safe args; an unregistered one is refused; **and every registered handler names a worker that exists and exports `perform/1`**, so a typo in the registry is caught here rather than in production.
- **Event tests in domain** — construction, validation, metadata, that it JSON-encodes.
- **EventBus tests** — that `emit/2` surfaces a failure and `announce/2` swallows one, including an adapter that raises. Stub adapters defined inside the test module.

---

## Phase 6: Verify

Run the SKILL.md checklist. The two that catch real bugs are running the workers suite **both alone and in the full run**, and **triggering the first event in a live dev app** and confirming the `oban_jobs` row reached `completed`. Everything else can be green while the app is broken (GOTCHAS #2).
