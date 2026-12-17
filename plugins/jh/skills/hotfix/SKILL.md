---
name: hotfix
description: Hotfix prod while main isn't ready. "start" branches release/X.Y from the tag prod runs. "finish" bumps a patch, optionally tries it on staging and promotes it with /jh:promote. It never touches main. "close" closes out the hotfix branch by merging release/X.Y into main, only when the user asks. Use when prod needs a fix that can't wait for main's next release.
argument-hint: "start | finish [staging[=settings|full]] | close"
---

# Hotfix

```
/jh:hotfix start                    # release/X.Y from the tag prod runs
… fix it test-first and commit it ([FIX]) on release/X.Y …
/jh:hotfix finish                   # patch tag → promote (main untouched)
/jh:hotfix finish staging           # … tried on staging first (data: settings sync)
/jh:hotfix finish staging=full      # … with a full copy of prod's data
/jh:hotfix close                    # close out the hotfix branch: merge release/X.Y into main
```

The scripts are in `${CLAUDE_PLUGIN_ROOT}/lib/deploy/` (call it `$S`). Run everything
from the project's root.

## start

1. Stop if tracked files have uncommitted changes. `git fetch -q origin --tags`.
2. **Prod's tag** `P`: `source $S/lib.sh; running_tag prod`. This is what's actually
   running. `X.Y` is its major.minor.
3. **Branch:**
   - If `origin/release/X.Y` exists, check it out and `git pull --ff-only`. It must
     contain `P` (`git merge-base --is-ancestor P HEAD`); stop if it doesn't.
   - Otherwise run `git switch -c release/X.Y P`, then `git push -u origin release/X.Y`.
4. Tell the user to fix it on this branch, test-first, with `[FIX]` commits, then run
   `/jh:hotfix finish`.

## finish

**Finish never touches `main`.** It doesn't merge, switch to `main` or push `main`. The
patch stays on `release/X.Y` until the user runs `/jh:hotfix close`.

1. **Preconditions:**
   - The branch is `release/X.Y`.
   - Tracked files are clean.
   - `git pull --ff-only` succeeds.
2. **Tag the patch:**
   - **Already tagged:** if the commits since the newest version tag on this branch are
     only `Deploy … to …` commits, the patch is already tagged (a re-run). Use that tag.
   - **Otherwise:** run `/jh:bump`. On `release/*` it bumps a patch, `X.Y.Z`.
3. **Push:** `git push -u origin release/X.Y` and `git push origin X.Y.Z`.
4. **Wait for the image:** run `$S/wait-image.sh X.Y.Z` in the background.
5. **Staging (only with `staging`):**
   1. Run `$S/env-keys.sh staging X.Y.Z`.
   2. Run `$S/deploy.sh staging X.Y.Z`. If its health wait fails, staging's database
      probably holds `main`'s newer migrations; the next step fixes that, so carry on.
   3. Rebuild staging's data so it matches prod's schema plus this patch's migrations, with
      the project's own staging data skill if it has one.
   4. Run `bin/check-staging`.
   5. Run `/jh:release-notes X.Y.Z staging`. It drafts the patch's release-channel post and
      asks before saving the notes to GitHub.
   6. Tell the user staging is ready to try. Promoting waits on their answer.
6. **Promote:** run `/jh:promote X.Y.Z`. It asks once, and its `Deploy X.Y.Z to prod`
   commit lands on this branch. If the user says no, stop. Re-running `finish` resumes at
   this step.
7. **Report**, then stop:
   - the patch;
   - prod's checks;
   - the state of staging;
   - the release to-dos due now (`$S/release-todo.sh`);
   - that `release/X.Y` is **not** merged into `main`. The user runs `/jh:hotfix close`
     when they're ready to close out the hotfix branch.

## close

Run it only when the user asks to close out the hotfix branch. Never run it as part of
`finish`.

1. **Preconditions:**
   - Tracked files are clean.
   - `git fetch -q origin --tags`. `release/X.Y` matches `origin/release/X.Y`.
   - **Unpushed local work on `main`:** `git log --oneline origin/main..main` must be
     empty. If it isn't, **stop**. List those commits and ask whether to push them along
     with the merge. Never publish them as a side effect.
   - **Release to-dos:** run `$S/release-todo.sh --at hotfix-close` and show the due items
     before merging. Some say how to resolve this close-out's conflicts.
2. **Merge:**
   ```
   git switch main && git pull --ff-only
   git merge --no-ff release/X.Y -m "Merge release/X.Y (X.Y.Z) into main"
   ```
   `X.Y.Z` is the newest tag on `release/X.Y`. For conflicts, `--ours` is `main` and
   `--theirs` is the release branch:

   | File | Resolution |
   |---|---|
   | `mix.exs`, `apps/*/mix.exs` | The **higher** version on each conflicting version line |
   | `_prod/docker-compose.yml` | The release branch's version: prod runs the patch now |
   | `_staging/docker-compose.yml` | `main`'s version |
   | Anything else | **Stop** and show the conflicts, with the resolution a due release to-do gives for that file, if any. Resolving code is the user's call: apply it only when they say so (`git merge --abort` undoes the merge) |

   Then `git add` the resolved files and run `git commit --no-edit`.
3. **Test:** run `mix test`. If it fails, report it and leave the merge unpushed.
4. **Push:** only if the tests pass, `git push origin main`.
5. **Report** the merge commit and the tests. Keep `release/X.Y`: later hotfixes on this
   line reuse it. Remove the release to-dos the close-out finished from `RELEASE-TODO.md`,
   and commit that on `main`.

## Rules

- Fix on `release/X.Y`, and merge it into `main` only through `close`, when the user asks.
  Never cherry-pick `main` into a release branch unless there's no other way.
- `finish` never touches `main`. Only `close` merges into `main` or pushes it.
- Prod changes only through `/jh:promote`. Its one question is the only prompt in `finish`
  that gates a deploy. The release notes may also ask whether to save new notes to GitHub.
- Release branches make patch releases only. Minor and major versions belong to `main`.
- The env files aren't in git, so they're the same on every branch, and promoting the
  patch pushes your local `_prod/*.env`. If they already hold changes meant for `main`'s
  next release, make sure the patch accepts them before promoting.
- Until `close` lands the merge, `/jh:promote` refuses every `main` release, because none
  of them contains the patch prod runs. After the merge, release `main` again.
