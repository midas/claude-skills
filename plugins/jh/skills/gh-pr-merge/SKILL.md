---
name: gh-pr-merge
description: Merge a GitHub pull request via CLI, delete the remote branch, then clean up the local branch. General-purpose PR merge (non-PRD). Use when user wants to merge a PR, mentions "gh-pr-merge", or wants to merge and clean up a pull request. Accepts a PR number or URL. Refuses PRD branches — use /prd-merge for those.
---

# Merge GitHub Pull Request

Merge a PR, delete the remote branch, and clean up locally. For **non-PRD** branches only — use `/prd-merge` for PRD branches.

## Arguments

The user provides a **PR number or URL** (e.g. `22`, `#22`, `https://github.com/OWNER/REPO/pull/22`).

## Workflow

### 1. Resolve the PR

```
gh pr view <number> --json number,title,headRefName,state
```

Confirm the PR is open. Abort if already merged or closed.

### 2. Validate non-PRD branch

Check that the PR's `headRefName` does **not** match the pattern `feat/prd-*`.

If it does, **abort** with:

> This skill does not merge PRD branches. Use `/prd-merge` instead.

### 3. Ensure branch is based on latest main

Stash any local changes, pull the latest `main` into the **local** `main`, and rebase the PR branch onto that local `main`. Force-push if the rebase produced new commits:

```
git stash
git checkout main
git pull --ff-only origin main
git checkout <branch>
git rebase main
git push --force-with-lease
git checkout -  # return to previous branch
```

**Record whether the stash actually created an entry.** `git stash` on a clean tree
prints `No local changes to save` and pushes nothing. Call this `STASHED=yes|no`.
Only if `STASHED=yes`, restore the work:

```
git stash pop
```

**If `STASHED=no`, do not run `git stash pop` at all.** It will not "fail harmlessly" —
if the stack holds any unrelated entry, `pop` succeeds and dumps a stranger's WIP onto
the current branch. When that application conflicts, git *keeps* the entry, so the same
thing happens on the next merge and every merge after it. Never infer `STASHED` from
`git stash list` being non-empty; the stack may hold entries that predate this run by
months. A clean tree means there is nothing of yours to restore.

If a `pop` you did authorize conflicts, stop and report it. Do not resolve or discard it
yourself — the entry is preserved, so hand the user the exact recovery command
(`git reset --hard HEAD` to abandon the application) and let them run it.

If `git pull --ff-only` fails (local `main` has diverged from `origin/main`), stop and report it — do not merge, reset, or rebase around it.

If the rebase fails due to conflicts, abort the rebase, restore the stash (same
`STASHED=yes` condition), and report the error — do not proceed with the merge.

### 4. Run tests

While still on the PR branch (after the rebase), run the full test suite:

```
mix test
```

If any tests fail, **abort** — do not merge. Report the failures to the user and return to the previous branch, restoring the stash only if `STASHED=yes`.

### 5. Merge the PR

Merge with a merge commit and delete the remote branch:

```
gh pr merge <pr-number> --merge --delete-branch
```

If the merge fails (e.g., conflicts, checks failing), report the error and abort.

### 6. Update local main

```
git checkout main && git pull
```

### 7. Clean up local branch

The remote branch is already deleted by `--delete-branch` above.

For the **local** branch, identify it from the PR's `headRefName` and **ask the user before deleting**:

> The remote branch `<branch>` has been deleted. Delete the local branch `<branch>` as well? (y/n)

If confirmed:

```
git branch -D <branch>
```

### 8. Report

Print a summary:
- PR number and title
- Merge result
- Branch cleanup status (remote deleted, local deleted or kept)
