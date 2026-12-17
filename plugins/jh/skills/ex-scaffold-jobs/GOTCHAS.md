# Known Gotchas

Hard-won from the BandIAmIn extraction. Read before starting.

## 1. Three repos exhaust Postgres's default connection limit

A `workers` app adds a third repo. In test, each sizes its pool to
`schedulers_online() * 2` and Postgrex opens the whole pool **eagerly at boot**,
so on a 16-core box three repos reserve ~108 connections against a stock
`max_connections` of 100.

The symptom is `FATAL 53300 (too_many_connections)` in whichever suite happens to
start last — which makes it look like a bug in that suite. **Do not fix it by
shrinking a pool**; that hides the ceiling and the next app hits it again. Fix
both ends:

- `docker-compose.yml`: `command: ["postgres", "-c", "max_connections=200", "-c", "shared_buffers=256MB"]`
- dev pools at `4` — a dev server does not need max_cases
- test pools at `schedulers_online() * 2` for the request-serving repos, with
  `timeout: 60_000` and `ownership_timeout: 60_000` (Postgrex's query timeout
  defaults to 15s and ownership must be at least as generous, or a slow test
  loses its connection mid-assertion)
- `queue_target: 5_000, queue_interval: 10_000` on the web repo — DBConnection
  drops a queued checkout after `queue_target`, and LiveView tests burst hard
  enough to hit it
- the workers repo at `5`: it exists for Oban's tables, and job tests check out
  the *domain* repo
- prod: a separate `DOMAIN_POOL_SIZE` (default `2`), since the domain repo is for
  migrations and seeds, not requests

Recreating the container is required for the `command` change to take effect;
the named volume keeps the data.

## 2. Green tests are not a working app

Two bugs in this extraction passed every test and broke the running app:

**Swoosh defaults its API client to hackney.** If the project removed hackney
(e.g. dropping a dependency that pulled it in), the app boots fine in test —
where `config :swoosh, :api_client, false` — and 500s in dev. Fix with
`{:req, "~> 0.5"}` and `config :swoosh, :api_client, Swoosh.ApiClient.Req`.

**`tzdata` depends on `hackney ~> 1.17`.** If hackney was removed for its
advisories, adding tzdata for the Cron timezone silently drags it back. Use
`{:tz, "~> 0.28"}` instead — pure Elixir, no HTTP client — and
`Calendar.put_time_zone_database(Tz.TimeZoneDatabase)`. Run `mix hex.audit`
after, not before.

So the checklist demands booting the app and triggering the real path. Do it.

## 3. `function_exported?/3` lies about unloaded modules

`JobSourceTest` discovers jobs via `:application.get_key(:workers, :modules)`,
but `function_exported?/3` answers `false` for a module the VM has not loaded.
The test then passes when run alone and fails in a suite, depending on what else
loaded first. Pipe the list through `Enum.filter(&Code.ensure_loaded?/1)` first.

## 4. The test adapter must send to the test process, not `self()`

An event emitted from a LiveView is emitted in the LiveView's process. An
adapter that `send(self(), ...)` delivers a message that process has no
`handle_info/2` clause for, which **terminates it** — and the crash looks like a
bug in the LiveView.

Find the test through `$callers`, the same chain the SQL sandbox follows.
`$callers` is nearest-first, so the **last** entry is the outermost process: the
test. Empty means nothing spawned us and `self()` already is the test. Same
applies to `Domain.JobQueue`'s test mode.

## 5. Job tests check out the domain repo, not the workers repo

`Workers.DataCase` must start the sandbox owner for **`Domain.Repo`**. A job
reaches domain data through it; `Workers.Repo` is for Oban's own tables. Getting
this backwards yields `DBConnection.OwnershipError` or, worse, fixtures that
commit for real.

A test asserting a job was *enqueued* is the exception: that one wants
`Workers.Repo`, and belongs in the workers app rather than in domain, because
the assertion is about Oban's tables.

## 6. The scoping repo will refuse Oban's inserts

If the project has a `ScopedRepo` that raises on unscoped queries, add
**`Oban.Job`** to its `@scoping_exceptions`. Oban's table has no tenant column
and a scoping repo would refuse every insert Oban makes. Keep `Workers.Repo` as
a plain `Ecto.Repo` for the same reason.

## 7. Events must not carry secrets

An event becomes a row of JSON in `oban_jobs`, which the Pruner keeps for the
retention window — sixty days by default. A single-use token valid for seven
days has no business living there, readable by anything with database access.

Carry **ids**. Mint credentials at send time, inside the job, via a domain
function. This usually means the context's public function loses a
`url_builder_fun` argument it took when it was sending inline, so expect to
update its callers and fixtures.

## 8. `announce/2` is a deliberate gap, not a solved problem

An event cannot be part of the transaction that caused it — the Oban adapter
inserts through a different repo — so `announce/2` swallows failures and returns
`:ok`. That is correct: the write is the fact, and a queue that is down must not
make a committed change look like a refused one.

But it means a dropped announcement is visible **only** in the error log. Say so
in the moduledoc and in the project's docs. The honest fix is an outbox table
written inside the same transaction; do not let `announce/2` read as though that
work is done.

## 9. The release will not start the workers app on its own

`Domain.JobQueue` reaches `workers` by Erlang message, so nothing *depends* on
it and the dependency graph does not know it is needed. A release assembled from
the web app alone starts with no queues running and **no error to say so**. List
`workers` explicitly in the release's `applications:`.

## 10. Naming: do not call the base macro `Domain.Event`

One project named it `Domain.Event`. If the project has, or will have, a calendar
or scheduling entity, that word is already taken by the thing users mean by it.
Use `Domain.SystemEvent` for the base macro and keep `Domain.Event` for the
domain entity. Concrete events are `Domain.Events.*` either way and are
unaffected. Renaming later touches every event module.
