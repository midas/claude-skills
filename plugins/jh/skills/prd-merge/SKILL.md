---
name: prd-merge
description: Merge a PRD pull request via CLI, delete the remote branch, then clean up the local branch. Only operates on PRD branches (feat/prd-*). Use when user wants to merge a PRD PR, mentions "prd-merge", or wants to finalize and merge a PRD pull request. Accepts a GitHub issue number/URL or a PR number/URL.
---

# Merge PRD Pull Request

Merge a PRD's pull request, delete the remote branch, and clean up locally. **Only operates on PRD branches** — refuses non-PRD PRs.

## Arguments

The user provides either:
- A **GitHub issue** number or URL (e.g. `1`, `#1`, `https://github.com/OWNER/REPO/issues/1`)
- A **GitHub PR** number or URL (e.g. `#22`, `https://github.com/OWNER/REPO/pull/22`)

## Workflow

### 1. Resolve the PR

**If given a PR number/URL** — use it directly:

```
gh pr view <number> --json number,title,headRefName,state
```

Confirm the PR is open. Abort if already merged or closed.

**If given an issue number/URL** — find the associated PR:

```
gh pr list --search "head:feat/prd-<N>" --json number,title,headRefName,state
```

If no PR is found, abort with a message. If multiple PRs match, list them and ask the user which one.

### 2. Validate PRD branch

Check that the PR's `headRefName` matches the pattern `feat/prd-*`.

If it does not, **abort** with:

> This skill only merges PRD branches (feat/prd-*). The PR's branch `<branch>` is not a PRD branch.

### 3. Stash, checkout, rebase, and force-push

Stash any uncommitted work, pull the latest `main` into the **local** `main`, then rebase the PRD branch onto that local `main` and force-push with lease:

```
git stash
git checkout main
git pull --ff-only origin main
git checkout <headRefName>
git rebase main
git push --force-with-lease origin <headRefName>
```

If `git pull --ff-only` fails (local `main` has diverged from `origin/main`), stop and report it — do not merge, reset, or rebase around it.

**Record whether the stash actually created an entry.** `git stash` on a clean tree
prints `No local changes to save` and pushes nothing. Call this `STASHED=yes|no` and
carry it to step 7 — it is the only thing that authorizes a later `git stash pop`.
Never infer it from `git stash list` being non-empty; the stack may hold unrelated
entries that predate this run by months.

If any step fails (e.g., rebase conflicts), report the error and abort. Do **not** proceed to merge.

### 4. Run tests and check for compiler warnings

While still on the PRD branch (after the rebase), run the full test suite:

```
mix test
```

If any tests fail, **abort** — do not merge. Report the failures to the user and return to the previous branch, restoring the stash only if `STASHED=yes`.

Then force-compile with warnings treated as errors to catch any warning introduced by this branch:

```
mix compile --force --warnings-as-errors
```

If it reports warnings, determine whether **this branch** introduced them before deciding to block:

1. List the files the branch changed: `git diff --name-only origin/main...HEAD`
2. For each warning, check whether it is in (or caused by) a changed file. When unsure, blame the warning line: `git log -1 -L <line>,<line>:<file>` — if the last touch is a commit on this branch, the branch introduced it.

- **Branch-introduced warnings** — **abort**. Fix them (or have the user fix them) and re-run before merging. A PRD merge must not land new warnings.
- **Pre-existing warnings** (already on `main`, untouched by this branch) — do **not** block the merge. Note them in the status summary so the user knows, and continue.

### 5. Decide whether to ask permission to merge

If **all** of the following are true, skip the confirmation and proceed straight to step 6:
- The rebase in step 3 applied cleanly (no conflicts)
- The force-push in step 3 succeeded
- All tests in step 4 passed
- The warnings check in step 4 found no branch-introduced warnings (pre-existing warnings are OK)
- `gh pr view <number> --json mergeable,mergeStateStatus` reports `mergeable: "MERGEABLE"` (clean merge, no conflicts with `main`)

Otherwise — including any flaky-test re-runs, unexpected stash output, pre-existing warnings worth noting, or non-`MERGEABLE` status — present a status summary and **ask for explicit permission**:

> **Ready to merge.** Here's what happened:
> - Stash: `<result>`
> - Rebase onto `main`: `<result>`
> - Force-push with lease to `origin/<headRefName>`: `<result>`
> - Tests: `<result>`
> - Compiler warnings: `<result — none / pre-existing only>`
> - Mergeable: `<result>`
>
> Proceed with merging PR #`<number>` — `<title>`? (y/n)

**Wait for the user to confirm.** If they decline, abort.

### 6. Merge the PR

Merge with a merge commit and delete the remote branch in one command:

```
gh pr merge <pr-number> --merge --delete-branch
```

If the merge fails (e.g., conflicts, checks failing), report the error and abort.

### 7. Update local main and restore stash

```
git checkout main && git pull
```

Then, **only if `STASHED=yes` from step 3**, restore the work:

```
git stash pop
```

**If `STASHED=no`, do not run `git stash pop` at all.** It will not "fail harmlessly" —
if the stack holds any unrelated entry, `pop` succeeds and dumps a stranger's WIP onto
the freshly merged `main`. When that application conflicts, git *keeps* the entry, so
the same thing happens on the next merge and every merge after it. A clean tree in
step 3 means there is nothing of yours to restore; leave the stack untouched.

If a `pop` you did authorize conflicts, stop and report it. Do not resolve or discard it
yourself — the entry is preserved, so hand the user the exact recovery command
(`git reset --hard HEAD` to abandon the application) and let them run it.

### 8. Local branch cleanup

`gh pr merge --delete-branch` (step 6) already deleted the local branch. **Do not ask** about deleting it — it's already gone. Only if it somehow still exists, delete it without prompting:

```
git branch -D <branch>
```

### 9. Report

Print a summary:
- PR number and title
- Merge result
- Branch cleanup status (remote and local both deleted by `--delete-branch`)
