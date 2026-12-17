---
name: bump
description: Bump an Elixir/Phoenix umbrella's versions with semantic versioning from commit tags, commit "Bump version." and tag it. Minor or major releases on main, patch releases on release/X.Y hotfix branches. Use when the user asks to bump, version or tag a release, or when /jh:release or /jh:hotfix needs a bump.
---

# Version Bump

Bumps every umbrella app that changed since the last version tag, bumps the root
version (the release version, shown in the footer), commits `Bump version.` and tags it
with the root version. It doesn't push and doesn't deploy: `/jh:release`, `/jh:hotfix`
and `/jh:promote` do that.

## 1. Check the branch

```
git rev-parse --abbrev-ref HEAD
```

| Branch | Releases it makes |
|---|---|
| `main` | Minor or major: `1.70.0` |
| `release/X.Y` | Patch only, on the `X.Y` line: `1.69.1` |

On any other branch, **stop** before running tests: don't edit a version, commit or
tag. Say which branch it is and that the bump was refused. Don't offer to switch
branches. A tag on a feature branch points at a commit that may never merge, or merges
under another SHA after a rebase, and the next bump then computes "changed since the
last tag" from dead history. If the user explicitly says to bump this branch anyway,
say what will happen to the tag, then proceed.

Minor numbers belong to `main` and patch numbers to release branches, so a hotfix tag
and a `main` tag can never collide.

## 2. Run the tests

`mix test`. If anything fails, **stop**: no bump, no commit.

## 3. Find the last version tag

```
git fetch -q origin --tags
git tag -l --merged HEAD --sort=-v:refname | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$' | head -1
```

- **The filter is required.** `-v:refname` sorts names that aren't versions (`backup/…`,
  `pre-migration`) ahead of every version, and such a tag usually points far back. The
  bump would then re-bump released work with plausible-looking numbers.
- **`--merged HEAD`** keeps it to tags on this branch's history: on `main`, not a
  hotfix tag that was never merged; on `release/X.Y`, not `main`'s newer releases.
- **Sanity-check it:** `git log --first-parent --oneline <tag>..HEAD` must not reach
  back past a `Bump version.` commit (`--first-parent` skips the bumps that arrive with a
  merged-back release branch). If it does, say so and stop.
- On `release/X.Y`, the tag must be `X.Y.something`; otherwise stop.
- No version tag at all: treat every app as changed.

## 4. Work out the bump levels

For each app in `apps/`, `git log <tag>..HEAD --oneline -- apps/<app>/`. For each
changed app, the **highest** level among its commits:

| Commit tag | Level |
|---|---|
| `[BREAKING]` | major |
| `[FEAT]` | minor |
| `[FIX]`, `[CHORE]`, `[TEST]`, `[DOCS]`, `[REFACTOR]`, anything else | patch |

The **root version** is bumped independently, from all commits since the tag, and
whenever any app is bumped. Then the branch caps it:

- **On `main`:** at least **minor**, even if every commit is a `[FIX]`.
- **On `release/X.Y`:** **patch** for the root and every app, whatever the commits say.
  If they carry `[FEAT]` or `[BREAKING]`, mention that hotfix branches are for fixes,
  and still bump patch.

patch `X.Y.Z → X.Y.(Z+1)`, minor `X.Y.Z → X.(Y+1).0`, major `X.Y.Z → (X+1).0.0`,
each from the version in that `mix.exs`.

Show the old and new versions (root and each app), then carry on without waiting.

## 5. Edit the versions

1. Each changed app's `apps/<app>/mix.exs`.
2. The root `mix.exs` `version:`.
3. **Compose files:** if `_prod/bin/release` supports `--no-follow`, the project deploys
   with `/jh:promote`, which pins each environment in its own `Deploy X.Y.Z to <env>`
   commit, so **don't touch any compose file**. Otherwise (a project still deployed by
   hand), set `_prod/docker-compose.yml`'s image tags to the root version, if it exists.

Apps that didn't change keep their versions.

## 6. Commit and tag

1. **The new tag must not exist:** `git rev-parse -q --verify refs/tags/X.Y.Z` must fail
   (tags were fetched in step 3). Tags are immutable; if it exists, stop and say so.
2. Stage the edited files **by name** (never `git add -A` or `git add .`).
3. `git commit -m "Bump version."`
4. `git tag X.Y.Z` (the root version).
5. `git status` to confirm.

## Rules

- **Never run `mix format`.** Formatting belongs to the commit that wrote the code. Here
  it would reformat the whole tree, and staging by name would leave those edits behind
  for someone to sweep into an unrelated commit. A bump touches version strings only.
- Only on `main` or `release/X.Y`, per step 1.
- Only compare against a version tag, per step 3.
- Never move or reuse a tag.
- Never push unless asked (`/jh:release` and `/jh:hotfix` push for you).
- Never skip the tests.
