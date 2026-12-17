# Managed worktrees

How `/jh:prd-work` keeps its work out of the checkout it was started from, so several sessions can work one repository at once.

## Where they live

`scripts/worktree.sh` puts every worktree in `<repo>-worktrees/<name>`, next to the main checkout and never inside it:

| Strategy | Name | Branch checked out |
|---|---|---|
| serial | `prd-<N>` | the PRD branch itself |
| parallel | `prd-<N>-lane-<k>` | `lane/prd-<N>-<k>`, tracking `origin/<prd-branch>` |

A branch can be checked out in only one worktree, so lanes work on their own local branches and push to the PRD branch with `git push origin HEAD:<prd-branch>`.

`worktree.sh create` copies the gitignored files a build needs from the main checkout (`.envrc`, `config/dev.exs`, `config/test.exs`). It also clones `deps` and `_build/test` (copy-on-write on APFS, so it's instant and costs no disk until something changes). There's no `_build/dev`, so compile and format with `MIX_ENV=test`.

## Running commands there

The shell's working directory doesn't reliably stay in a worktree between commands, so start each command with `cd <worktree> && …`, or use `git -C <worktree> …`. A command that names no worktree runs in the main checkout, and that's where mistakes happen.

## Test databases

Every worktree gets its own test database through `MIX_TEST_PARTITION`, which the project's `config/test.exs` appends to the database name:

- **serial:** `_prd<N>`;
- **lanes:** `_prd<N>_lane<k>`.

The names carry the PRD number, so two sessions working different PRDs never share one. `worktree.sh create … <partition>` creates and migrates it. Run every test in that worktree with the same `MIX_TEST_PARTITION`, and run suites per app, never from an umbrella root.

A new migration has to be migrated into each worktree's partition before that worktree's tests see it: `cd <worktree>/apps/<app with migrations> && MIX_ENV=test MIX_TEST_PARTITION=<p> mix ecto.migrate`. Fill a generated migration in before running any test, or the database records the empty stub as applied.

When the project's test config doesn't read `MIX_TEST_PARTITION`, the script says so. Worktrees then share one test database, so never run two suites at once.

## Safety

- **Leave the main checkout on its branch.** Only read it (`git -C <main> status`, `log`).
- **Commit only your own paths,** by name. Never `git add -A`.
- **The stash is shared** by every worktree and every session. Set work aside with a WIP commit instead; if you must stash, use `git stash push -u -m "<unique tag>"`, then apply it by its SHA and drop it.
- **Align a clean worktree with `git merge --ff-only origin/<branch>`.** This environment refuses `git reset --hard`.
- **Leave other sessions' worktrees alone,** including any in `<repo>-worktrees/` that this run didn't create.

## Cleaning up

At the end of SKILL.md step 4, once the PR is open, for each worktree this run created:

1. **Check it has nothing left:** `git -C <worktree> status --porcelain` is empty, and its HEAD is on the PRD branch on GitHub. Either `git merge-base --is-ancestor <head> origin/<prd-branch>`, or, after a rebase rewrote its commits, `git cherry origin/<prd-branch> <head>` lists no `+` lines.
2. **Check nothing else is using its test database:** `pg_stat_activity` shows no connections to it.
3. **Remove it:** `scripts/worktree.sh remove <name> <partition>`. This drops the test database and removes the worktree (and the `<repo>-worktrees` folder once it's empty).
4. **Delete its local branch:** a `lane/` branch, or the local copy of the PRD branch, which `origin/<prd-branch>` keeps for the PR. Use `git branch -d <branch>`. Only when `-d` refuses because the commits were rebased or aren't merged locally, and step 1's check passed, use `-D`.
5. **Drop everything else the run created:** a test database made outside a worktree (an extra partition for a one-off run), or tables or rows a run added to a shared test database. List the test databases (`psql … -c "select datname from pg_database"`) and drop only the run's own.
6. **Confirm:**
   - `git worktree list` shows the main checkout and no worktree of this PRD;
   - `git branch --list 'lane/prd-<N>-*' 'feat/prd-<N>*'` is empty;
   - no database named for this PRD's partitions remains.
