---
name: promote
description: Promote a release tag to prod, the only path to prod for releases, hotfix patches and rollbacks. Read-only preflight (promotion rule, image, prod env keys, commits and migrations), one confirmation, then a "Deploy X.Y.Z to prod" commit, the release on the droplet and a health check. Use when the user wants to deploy, ship, promote or roll back prod, or after /jh:release or /jh:hotfix.
argument-hint: "[X.Y.Z] [rollback]"
---

# Promote to prod

```
/jh:promote                    # the tag staging runs (no staging: the newest tag on this branch)
/jh:promote 1.69.1             # a specific tag
/jh:promote 1.68.0 rollback    # an older tag than prod's
```

The scripts are in `${CLAUDE_PLUGIN_ROOT}/lib/deploy/` (call it `$S`). Run them from the
project's root. They're shared with `/jh:release` and `/jh:hotfix`.

## Workflow

1. **Branch.** It must be `main` or `release/X.Y`, because the deploy commit lands on it.
   `git fetch -q origin --tags`, then `git pull --ff-only`. Stop if the branch has diverged.
2. **Tag.** If none was given, use `_staging/docker-compose.yml`'s pin when the project has
   staging (`source $S/lib.sh; pinned_tag staging`), else the newest version tag merged
   into `HEAD`. The tag must be in this branch's history
   (`git merge-base --is-ancestor <tag> HEAD`). If it isn't, say which branch to switch to:
   `release/X.Y` for a patch, `main` for a `main` release.
3. **Preflight:** `$S/preflight.sh <tag> [rollback]`. It's read-only.
   - It reads the tag prod's droplet runs. Unless this is a rollback, the target must
     contain it, so a hotfix that isn't merged into `main` yet can't be dropped.
   - It checks the promotion rule, the image, and the keys in the env files prod will run
     with: your local `_prod/*.env`, or for a rollback, the ones that tag last ran with.
   - It lists the commits, and the new migrations labelled `safe`, `breaks` (a rollback
     past it fails) or `check` (read it). A rollback past a `breaks` migration is refused.

   **If it fails, stop:** report each ✗ and its fix. Don't ask and don't deploy.

   Unless this is a rollback, also run `$S/release-todo.sh --at promote --prod <tag>`. It
   shows which release to-dos will be due once `<tag>` is in prod. Read each due item in
   `RELEASE-TODO.md` and sort it into **must do** (the promotion makes it necessary: a
   backfill or manual step for what ships, a check of what ships, anything that goes stale
   or wrong if left, and anything that must happen *before* the deploy) and **could do**
   (due and possible now, but nothing breaks if it waits: `now` items, a contract step whose
   expand release is already in prod, a dated cleanup). For a rollback, still read the list
   for `Before rolling prod back past …` items: those are must-dos before the deploy.
4. **Ask once** with AskUserQuestion. This is the only question before prod changes. (Step 7
   may ask afterwards whether to save new release notes.) Header
   `Promote`. Question: `Promote <tag> to prod (now <prod's tag>)?`. In the question,
   include the commit count, any migrations with their labels (and so whether prod could
   roll back afterwards), whether the tag ran on staging, and for a rollback, that the
   newer migrations stay. Also name the release to-dos the promotion makes due, the must-dos
   first, and say if any must be done before the deploy. Options:
   `Promote <tag>` and
   `Don't promote`. Anything but `Promote` stops here, with nothing changed.
5. **Deploy:** `$S/deploy.sh prod <tag>`. It commits `Deploy <tag> to prod`, with the
   previous tag and its rollback command in the commit body, and pushes the branch. It
   saves prod's current env files in `~/.env-history/<prod's tag>/` on the droplet, then
   pushes the release script, compose file, your local `_prod/*.env` and the maintenance
   pages (`--no-push-nginx`). On a rollback it restores the env files the older tag ran
   with instead. Then it runs `~/bin/release --no-follow` on the droplet, and waits up to 90s for the app to run the tag without restarting.
   It takes about a minute, and prod shows its maintenance page meanwhile.
   If it stops with "the release on … failed", a step of the release (usually a migration
   or seed) crashed even if the app came up: stop, show the user the error it printed, and
   don't verify or write release notes. Prod is pinned to the tag but not fully released.
   The user chooses between fixing forward with a new release and rolling back
   (`/jh:promote <previous tag>`, checked against the migrations as usual).
6. **Verify:** `bin/check-prod`, if the project has it (read-only). Otherwise the
   deploy's own health wait is the check.
7. **Release notes,** except for a rollback: run `/jh:release-notes <tag> prod <prod's
   previous tag>`. It merges the notes saved for each release the promotion covers into one
   post, word for word, so it matches what staging was told. It drafts notes only for a
   release that has none, and asks before saving them to GitHub.
8. **Report** the tag prod runs now, the checks, the release-channel post, and **how to
   roll back**. It's also in the
   deploy commit's body, so `git log -3 -- _prod/docker-compose.yml` answers it later:
   - `/jh:promote <previous tag> rollback`
   - by hand: pin `<previous tag>` in `_prod/docker-compose.yml`, commit
     `Deploy <previous> to prod`, then
     `bin/push-orchestration --env=prod --only-push-compose` and
     `ssh <host> '~/bin/release'`.
   - If the release added migrations, rolling back doesn't undo them; the commit body lists
     them with their labels, and leaves out the rollback command when one is `breaks`.

   Then run `$S/release-todo.sh`, which reads the tag prod now runs, and suggest the due
   items as next steps in two groups, as sorted in step 3: **Must do** and **Could do**.
   For each, say in a line what it is and why it's in that group, and whether you can do it
   yourself (a backfill, a query, a check) or it needs the user or an agent. Offer to do the
   ones you can, must-dos first; still ask before any write to prod. When one is done,
   remove it from `RELEASE-TODO.md` on `main` and commit.

## When it fails

- **Preflight ✗:** fix the cause first. For example, add the missing keys to your local
  `_prod/*.env` (the deploy pushes them; don't push them ahead of it), wait for CI, or
  switch branch. Then run it again.
- **The deploy or the check fails after the release:** report what the scripts printed
  and the app's last logs (`ssh <host> 'cd ~ && docker compose logs --tail 100 app'`).
  Offer the rollback. Don't retry or roll back without the user's answer.
- **The `Deploy … to prod` commit pushed, but the release never ran:** the pin and prod
  now disagree. Say so; a re-run of `/jh:promote <tag>` redeploys it.

## Rules

- **Never touch prod without step 4's yes,** and only through `deploy.sh`. A yes counts
  for this one promotion only.
- Never run a promotion whose preflight failed, and never edit the scripts to get past one.
- Read-only on prod otherwise: `preflight.sh` and `bin/check-prod` only look.
- The deploy commit changes only `_prod/docker-compose.yml`. `deploy.sh` refuses to run
  if anything else is staged.
