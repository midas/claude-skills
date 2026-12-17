---
name: prd-close
description: Close out a completed PRD by verifying all child issues are code-complete and creating a merge PR (GitHub) or updating local status (local). Use when user wants to close a PRD, merge a PRD, ship a PRD, or finalize a PRD's implementation. Takes a GitHub issue number, URL, or local PRD number as argument.
---

# Close PRD

Verify all implementation issues are done and finalize the PRD.

## Mode Detection

Determine whether the project uses GitHub:

```bash
gh repo view &>/dev/null 2>&1
```

- **GitHub mode**: Command succeeds — use `gh` CLI for issues and PRs.
- **Local mode**: Command fails — read/update artifacts in `docs/prds/`.

## Arguments

The user provides either:
- **GitHub mode**: A PRD GitHub issue number or URL (e.g. `42`, `#42`, or a full GitHub URL).
- **Local mode**: A PRD number or file path (e.g. `1`, `PRD-1`, or `docs/prds/PRD-1.md`).

The **last** argument may be a **mode**: `afk` (or `auto`) or `hitl` (default). When omitted, defaults to `hitl`.

- `hitl` — human-in-the-loop: ask questions and confirm as usual.
- `afk` / `auto` — autonomous: skip all prompts, make decisions independently. In GitHub mode, document decisions as issue comments. In local mode, append decisions to a `## Closure Notes` section in the PRD file.

Examples: `/prd-close 42 afk`, `/prd-close PRD-1`, `/prd-close docs/prds/PRD-3.md hitl`

An optional `--base <ref>` describes the **branch this PRD's work was built on** — the branch to rebase onto for a clean stack (default `main`). `/gh-issues-tdd` passes this when the PRD is stacked on a dependency. When omitted, the build base is resolved from the PRD issue's `## Depends on` section (see step 5).

**The merge PR itself is always opened against `main`.** Stacked dependencies are merged to `main` first; once they land, rebasing this PR's branch onto `main` produces a clean diff. The build base controls only the rebase target and PR-body annotation, not the PR's target branch.

## Workflow

### 1. Parse the PRD

#### GitHub mode

Extract the issue number from the argument. Fetch the PRD issue:

```
gh issue view <number> --json number,title,labels,state,body
```

Confirm it has the `prd` label. Abort if not.

#### Local mode

Read `docs/prds/PRD-<N>.md`. Confirm frontmatter has `labels: [prd]` and `status: open`. Abort if not found or already closed.

#### `dont-work` guard (both modes)

If the PRD carries the `dont-work` label, it is off-limits — do not close it, rebase its branch, or open a merge PR:

- **`afk` mode** → **abort**, reporting that the PRD is labelled `dont-work`. Do not comment on the PRD.
- **`hitl` mode** → stop, report the label, and ask for explicit confirmation before continuing.

The label applies to the whole PRD, including all of its child issues, so a `dont-work` PRD never reaches closure through automation.

#### Machine claim guard (GitHub mode)

Resolve the PRD's claim per `/gh-issues-tdd`'s [CLAIMS.md](../jh:gh-issues-tdd/CLAIMS.md):

```
MACHINE="$(hostname -s)"
CLAIM_LABELS=$(gh label list --limit 200 --json name,description --jq '[.[] | select(.description | startswith("Machine claim")) | .name]')
```

If the PRD carries a claim belonging to a **different** machine, that machine owns the branch and the
merge PR:

- **`afk` mode** → **abort**, reporting which machine holds the claim. Do not rebase, force-push, or
  open a PR — the owning machine may have unpushed commits, and a force-push would destroy them.
- **`hitl` mode** → stop, report the holder, and ask for explicit confirmation before continuing.

An unclaimed PRD, or one claimed by `$MACHINE`, proceeds normally. Leave the claim label **in place**
when closing — claims are permanent provenance and are never released automatically. Local mode has
no claims; skip this guard.

### 2. Find all child issues

#### GitHub mode

Use the GraphQL API to find cross-referenced issues (children use `[PRD-N]` title prefix):

```
gh api graphql -f query='{ repository(owner:"OWNER", name:"REPO") {
  issue(number: N) { timelineItems(first: 100, itemTypes: [CROSS_REFERENCED_EVENT]) {
    nodes { ... on CrossReferencedEvent { source { ... on Issue {
      number title state labels(first:10) { nodes { name } } } } } } } } } }'
```

Filter to issues whose title starts with `[PRD-N]`.

#### Local mode

List all files in `docs/prds/PRD-<N>/` and read each file's frontmatter.

### 3. Verify code-complete

For each child issue:
- If it has the `test-plan` label → **skip** (test-plan issues do not block closure)
- Otherwise → it **must** have `code-complete` status/label

If any non-test-plan child is missing `code-complete`:
- List the blocking issues with their number, title, and current status
- **Abort** — do not proceed

### 4. Find the feature branch

Look for a branch matching `feat/prd-<N>/*` or `feat/prd-<N>`:

```
git branch -a | grep "feat/prd-<N>"
```

Confirm it exists on the remote (if applicable). If multiple branches match:
- **`hitl`**: ask the user which one.
- **`afk`**: pick the most recently updated branch and document the decision.

### 5. Rebase onto the build base

Resolve the build base: use the `--base <ref>` argument if provided; otherwise resolve from the PRD issue's `## Depends on` section — no section → `main`; an **open** dependency that has a branch → that branch; dependencies already merged to `main` → `main`. Call it `BUILD_BASE`.

Before finalizing, rebase the feature branch onto `BUILD_BASE` so it carries the latest dependency commits (and produces a clean diff once the dependency lands in `main`):

```
git fetch origin <BUILD_BASE>
git rebase origin/<BUILD_BASE>
```

If the rebase succeeds, force-push the rebased branch:

```
git push --force-with-lease
```

If the rebase fails due to conflicts:
- **`hitl`**: stop and show the conflicts to the user for resolution.
- **`afk`**: abort the rebase (`git rebase --abort`), document the conflict, and **abort**.

When `BUILD_BASE` is not `main`, also look up the dependency's PR for the body annotation:

```
gh pr list --head <BUILD_BASE> --json number,url --jq '.[0]'
```

### 6. Finalize

#### GitHub mode — create the PR

**Title**: `[PRD-<N>] <PRD title>` (strip any existing `[PRD-N]` prefix from the title to avoid duplication)

**Body** (use HEREDOC for formatting):

```markdown
## Summary

Implements PRD #<N>: <PRD title>

<!-- Include the next section ONLY when BUILD_BASE is not main -->
## Stacked on

This PRD is built on top of `<BUILD_BASE>` (PR #<dep PR number> — <dep PR url>). **Do not merge this PR until the dependency PR is merged to `main` first.** Once the dependency lands, rebase this branch onto `main` for a clean diff.

## Child Issues

Closes #<child1> — <child1 title>
Closes #<child2> — <child2 title>
...

Closes #<parent PRD number>

## Test Plan

- [ ] All child issues verified code-complete
- [ ] See test plan: #<test-plan issue number> (if one exists)
```

Create with `--base main` — the PR always targets `main`, even when the work is stacked. The dependency PR will merge first; this PR's diff becomes clean once this branch is rebased onto the updated `main`.

```
gh pr create --base main --head <branch> --title "<title>" --body "<body>"
```

#### Local mode — update status

1. Update each child issue file's frontmatter: `status: closed`
2. Update the PRD file's frontmatter: `status: closed`
3. Report the feature branch name — the user can create a PR manually if they have a remote.

### 7. Report

Print a summary of what was included.

**GitHub mode**: Print the PR URL.

**Local mode**: Print the list of closed issue files and the feature branch ready to merge.

In `afk` mode with GitHub, also comment the PR URL on the PRD issue:

```
gh issue comment <N> --body "**PRD PR created** (afk mode): <PR URL>

Includes: <list of child issue numbers>"
```
