---
name: versions
description: Show which release each environment (prod, staging) is running and which its compose file pins, plus main's newest tag and where it has run. Read-only, in any project with _<env>/docker-compose.yml pins. Use when the user asks what version prod or staging is on, running or at, or what's deployed where.
---

# Versions

From the project's root:

```
${CLAUDE_PLUGIN_ROOT}/lib/deploy/versions.sh
```

```
          running   pinned (main)
prod      1.66.0    1.66.0
staging   1.69.0    1.69.0
main newest tag 1.69.0: on staging; 0 commit(s) since
```

- **running** is the tag of the container from the app's image on the droplet, read over SSH
  with `docker ps`. **pinned** is the tag in `_<env>/docker-compose.yml` on this branch.
- A `?` means it couldn't read the droplet: SSH failed, or no container from the app's
  image is running. Say which, if the output shows it.
- **running ≠ pinned** usually means a deploy commit on another branch (a hotfix on
  `release/X.Y`) or a deploy that didn't finish.
- **The last line** names `main`'s newest tag, where it runs, and how many commits (not
  counting bumps and deploys) `main` has on top of it.
- **A `note:` line** means prod runs a hotfix that isn't merged into `main` yet.

Then show the release to-dos, judged against the tag prod runs (leave out `--prod` if prod
showed `?`):

```
${CLAUDE_PLUGIN_ROOT}/lib/deploy/release-todo.sh --prod <prod's running tag>
```

It lists the open items in the project's `RELEASE-TODO.md` (as it stands on `main`): the
due ones first (`!`), then what each later one waits for. It prints nothing when the project
has no list.

Show both outputs as is, then a one-line reading: for example, "staging is ahead of prod by
1.67.0 to 1.69.0; promote with `/jh:promote`. 2 release to-dos are due."

## Rules

- Read-only: it never deploys, commits or changes a droplet. To change versions, use
  `/jh:release`, `/jh:promote` or `/jh:hotfix`. It doesn't edit `RELEASE-TODO.md` either;
  remove an item only when the user says it's done.
- It finds each droplet from `bin/push-orchestration`. It uses the `--dry-run` output if
  the script has that option, or else the one non-root `user@host` the script names. The
  port comes from `DEPLOY_PORT=` in the script, or else your ssh config.
