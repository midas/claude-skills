---
name: release
description: Release main: bump and tag it with /jh:bump, push, wait for CI to build the image, then deploy it to staging and validate staging (or, in a project without staging, hand it to /jh:promote). Resumes where a release left off, so it's safe after a manual /jh:bump or an interrupted run, and never bumps twice. Never touches prod. Use when the user wants to release main, cut a release, or put main on staging.
---

# Release main

```
/jh:release
```

Makes a minor (or major) release from `main` and puts it on staging. Prod changes only
through `/jh:promote`. The scripts are in `${CLAUDE_PLUGIN_ROOT}/lib/deploy/` (call it
`$S`). Run everything from the project's root.

## Workflow

1. **Preconditions:**
   - The branch is `main`. Otherwise stop; hotfixes use `/jh:hotfix`.
   - Tracked files are clean (`git diff --quiet && git diff --cached --quiet`). Untracked
     files are fine.
   - `git pull --ff-only` succeeds.
   - The project can deploy unattended: `bash -c "source $S/lib.sh; require_deployable"`.
   - **Release to-dos:** run `$S/release-todo.sh --at release` and show it. If a due item
     has to happen before this release (for example, "merge PR #N before releasing"), stop
     and ask whether to do it first. The other due items go in the report.
2. **Where is the release?** Run `$S/release-state.sh` (read-only). Its last line names the
   step to start from; skip every step before it. Say which step you're resuming at and why
   (its ✓/• lines).

   | Last line | Meaning | Start at |
   |---|---|---|
   | `bump` | Commits since the newest version tag | 3 |
   | `push X.Y.Z` | Already bumped (e.g. a manual `/jh:bump`), not pushed | 4 |
   | `build X.Y.Z` | Pushed, CI hasn't built the image yet | 5 |
   | `deploy X.Y.Z` | Built, staging doesn't run it | 6 |
   | `check X.Y.Z` | Staging already runs it | 6.3 and 6.4 only: nothing new to release |
   | `promote X.Y.Z` | Built, and the project has no staging | 7 |

   Commits since the tag that are only `Deploy X.Y.Z to <env>` don't count; they pin
   environments, not code.
3. **Bump:** run `/jh:bump`. The tests must pass. It commits `Bump version.` and tags
   `X.Y.Z`.
4. **Push:** `git push origin main`, then `git push origin X.Y.Z`. The tag push starts CI.
5. **Wait for the image:** `$S/wait-image.sh X.Y.Z`. It can take 10 minutes, so run it
   in the background and wait for it to finish. If it times out, report it and point at
   the CI run (`gh run list --limit 3`).
6. **Staging,** when the project has `_staging/docker-compose.yml`:
   1. `$S/env-keys.sh staging X.Y.Z`. It checks your local `_staging/*.env`, which the
      deploy pushes. If keys are missing, stop: add them to `_staging/*.env` and re-run
      `/jh:release`; it resumes here. Don't push env files ahead of the deploy.
   2. `$S/deploy.sh staging X.Y.Z`: it commits `Deploy X.Y.Z to staging`, saves staging's
      env files in `~/.env-history/`, pushes the release script, compose file and env
      files, releases and waits for the app.
      If it stops with "the release on … failed", a step of the droplet's release (usually
      a migration or seed) crashed even if the app came up: staging is pinned to the tag
      but not fully released. Stop and report the error it printed. Fix forward: fix the
      cause on `main` and make a new release (a re-run resumes at the bump); never move
      the tag. To see the failure again, re-run the step on the droplet, for example
      `docker compose run --rm -T release_tasks bin/migrate_domain`.
   3. `bin/check-staging`, if the project has it.
   4. **Release notes:** run `/jh:release-notes X.Y.Z staging`. It drafts the
      release-channel post, or reuses notes already saved for the tag. It asks before
      saving anything to GitHub.
7. **No staging:** run `/jh:promote X.Y.Z`. It asks before touching prod, and writes prod's
   release notes after the deploy.
8. **Report:**
   - the tag, the commits in it, and the step it resumed from if not the start;
   - where it's running, and the checks;
   - the release-channel post, and whether its notes were saved;
   - the release to-dos still due;
   - the next step: try it on staging, then `/jh:promote`.

   Staging keeps its data, and the release's migrations run on it. If the project has a
   staging data skill (for example `/<project>:staging-sync`), mention it, but don't run it.

## Rules

- Never touches prod. In a project without staging, `/jh:promote` and its one question
  are the only way in.
- Never bump twice: when `release-state.sh` says the release is already tagged, carry on
  with that tag.
- Don't skip the tests or the image wait. Don't deploy a tag CI hasn't built.
- Don't release from anything but `main`.
- Keep `RELEASE-TODO.md` current, committing changes on `main`. Add an item when the
  release puts work off. Remove an item once it's done.
- If a step fails, stop there and report it. Re-running `/jh:release` resumes from the
  failed step. A pushed tag is immutable: fix forward with a new release, never by moving it.
