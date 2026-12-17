---
name: gh-pr-create
description: Create a GitHub pull request for a standalone (non-PRD) issue. Finds the feature branch, builds a title and body from the issue, and opens the PR. Use when user wants to create a PR, open a pull request, or mentions "gh-pr-create". Accepts a GitHub issue number or URL. Refuses PRD branches — use /prd-close for those.
---

# Create GitHub Pull Request

Create a PR for a **standalone** (non-PRD) issue. Refuses PRD branches — use `/prd-close` for those.

## Arguments

The user provides a **GitHub issue number or URL** (e.g. `25`, `#25`, `https://github.com/OWNER/REPO/issues/25`).

The **last** argument may be a **mode**: `afk` (or `auto`) or `hitl` (default). When omitted, defaults to `hitl`.

- `hitl` — human-in-the-loop: prompt for missing info and ask questions as usual.
- `afk` / `auto` — autonomous: skip all prompts, make decisions independently, and document each decision as a comment on the GitHub issue (`gh issue comment <N> --body "..."`).

Examples: `/gh-pr-create 25 afk`, `/gh-pr-create 25`, `/gh-pr-create #25 hitl`

An optional `--base <ref>` describes the **branch this work was built on** (default `main`). `/gh-issues-tdd` passes this when the work is stacked on a dependency's branch. When omitted, the build base is resolved from the issue's `## Depends on` section (see step 5.5).

**The PR itself is always opened against `main`.** Stacked dependencies are merged to `main` first, so by the time this PR is reviewed/merged its diff will be clean. The build base is used only to detect stacking, annotate the PR body, and warn about merge order.

If no issue number is provided and mode is `afk`, **abort** — cannot prompt for input in autonomous mode. In `hitl` mode, prompt the user for an issue number.

## Workflow

### 1. Fetch the issue

```
gh issue view <number> --json number,title,body,labels,state
```

Confirm the issue is open. Abort if closed.

### 2. Refuse PRD and off-limits issues

Check the issue's labels for `prd`. If found, **abort** with:

> This skill creates PRs for standalone issues. Use `/prd-close` for PRD issues.

Check the issue's labels for `dont-work`. If found, do **not** open a PR:

- **`afk` mode** → **abort**, reporting that the issue is labelled `dont-work`. Do not comment on the issue.
- **`hitl` mode** → stop, report the label, and ask for explicit confirmation before continuing.

Any already-committed work stays on its branch untouched — an off-limits issue simply does not get a PR opened for it.

Finally, resolve the issue's machine claim per `/gh-issues-tdd`'s [CLAIMS.md](../jh:gh-issues-tdd/CLAIMS.md):

```
MACHINE="$(hostname -s)"
CLAIM_LABELS=$(gh label list --limit 200 --json name,description --jq '[.[] | select(.description | startswith("Machine claim")) | .name]')
```

If the issue's labels intersect `CLAIM_LABELS` with a name other than `$MACHINE`, another machine
owns this work and its branch:

- **`afk` mode** → **abort**, reporting which machine holds the claim. Do not push to or open a PR
  for a branch this machine does not own.
- **`hitl` mode** → stop, report the holder, and ask for explicit confirmation before continuing.

An unclaimed issue, or one claimed by `$MACHINE`, proceeds normally. Leave the claim label **in
place** — claims survive PR creation and merge as permanent provenance.

### 3. Find the branch

Look for a branch matching the issue number:

```
git branch -a | grep -E '(feat|fix)/<N>/'
```

If no branch is found, abort with a message. If multiple branches match:
- **`hitl`**: list them and ask the user which one.
- **`afk`**: pick the most recently updated branch and comment the decision on the issue.

Confirm the branch has been pushed to the remote. If not:

```
git push -u origin <branch>
```

### 4. Check for existing PR

```
gh pr list --head <branch> --json number,title,state
```

If an open PR already exists, report it and abort.

### 5. Resolve the build base (for stacking awareness)

If a `--base <ref>` argument was provided, use it. Otherwise resolve from the issue's `## Depends on` section (the same rule `/gh-issues-tdd` uses — that skill is canonical):

- No `## Depends on` section → `BUILD_BASE=main`.
- For each dependency `#D`: if `gh issue view <D> --json state` is **CLOSED** → already in `main` (contributes nothing). If **OPEN** and a branch `(feat|fix)/<D>/...` exists → that branch.
- One or more active dependency branches → `BUILD_BASE` = that branch (the work is **stacked** on it). All merged → `BUILD_BASE=main`.

If `BUILD_BASE` is not `main`, also look up the dependency's PR (if any) so we can reference it in the PR body:

```
gh pr list --head <BUILD_BASE> --json number,url --jq '.[0]'
```

### 5.5. Build PR title and body

**Title**: Use the issue title, prefixed with the label-derived tag:
- `bug` label → `[FIX] <issue title>`
- `feature-request` label (or no type label) → `[FEAT] <issue title>`

Keep the title under 70 characters — truncate the issue title if needed.

**Body** (use HEREDOC for formatting):

```markdown
## Summary

Closes #<issue number> — <issue title>

<!-- Include the next section ONLY when BUILD_BASE is not main -->
## Stacked on

This PR is built on top of `<BUILD_BASE>` (PR #<dep PR number> — <dep PR url>). **Do not merge this PR until the dependency PR is merged to `main` first.** Once the dependency lands, this branch should be rebased onto `main` for a clean diff.

## Test plan

- [ ] <derive from acceptance criteria in issue body, one checkbox per criterion>
```

### 6. Create the PR

The PR always targets `main`, even when the work is stacked. The dependency PR will merge first; this PR's diff becomes clean after rebasing onto the updated `main`.

```
gh pr create --base main --head <branch> --title "<title>" --body "<body>"
```

### 7. Report

Print the PR URL.

In `afk` mode, also comment the PR URL on the issue:

```
gh issue comment <N> --body "**PR created** (afk mode): <PR URL>"
```
