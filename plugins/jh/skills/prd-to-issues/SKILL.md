---
name: prd-to-issues
description: Break a PRD into independently-grabbable issues using tracer-bullet vertical slices. Supports both GitHub issues and local file artifacts. Use when user wants to convert a PRD to issues, create implementation tickets, or break down a PRD into work items.
---

# PRD to Issues

Break a PRD into independently-grabbable issues using vertical slices (tracer bullets).

## Mode Detection

Determine whether the project uses GitHub:

```bash
gh repo view &>/dev/null 2>&1
```

- **GitHub mode**: Command succeeds — use `gh` CLI for issues and labels.
- **Local mode**: Command fails — write artifacts to `docs/prds/PRD-<N>/`.

## Process

### 1. Locate the PRD

**GitHub mode:** Ask the user for the PRD GitHub issue number (or URL). If the PRD is not already in your context window, fetch it with `gh issue view <number>` (with comments).

**Local mode:** Ask the user for the PRD file path (e.g., `docs/prds/PRD-1.md`) or PRD number. If given a number, read `docs/prds/PRD-<N>.md`. Confirm the file exists and has `status: open` in frontmatter.

### 2. Explore the codebase (optional)

If you have not already explored the codebase, do so to understand the current state of the code.

### 3. Draft vertical slices

Break the PRD into **tracer bullet** issues. Each issue is a thin vertical slice that cuts through ALL integration layers end-to-end, NOT a horizontal slice of one layer.

Slices may be 'HITL' or 'AFK'. HITL slices require human interaction, such as an architectural decision or a design review. AFK slices can be implemented and merged without human interaction. Prefer AFK over HITL where possible.

<vertical-slice-rules>
- Each slice delivers a narrow but COMPLETE path through every layer (schema, API, UI, tests)
- A completed slice is demoable or verifiable on its own
- Prefer many thin slices over few thick ones
</vertical-slice-rules>

### 4. Quiz the user

Present the proposed breakdown as a numbered list. For each slice, show:

- **Title**: short descriptive name
- **Type**: HITL / AFK
- **Blocked by**: which other slices (if any) must complete first
- **User stories covered**: which user stories from the PRD this addresses

Ask the user:

- Does the granularity feel right? (too coarse / too fine)
- Are the dependency relationships correct?
- Should any slices be merged or split further?
- Are the correct slices marked as HITL and AFK?

Iterate until the user approves the breakdown.

### 5. Create the issues

Create issues in dependency order (blockers first) so you can reference real issue numbers in the "Blocked by" field.

#### GitHub mode

For each approved slice, create a GitHub issue using `gh issue create`.

**Title convention:** Prefix every issue title with `[PRD-<number>]` where `<number>` is the parent PRD issue number. Example: `[PRD-1] Team admin authorization rules`.

Before creating the first issue, check if a `prd-issue` label exists in the repo (`gh label list --search prd-issue`). If it doesn't, create it (`gh label create prd-issue --color 1D76DB --description "Child issue of a PRD"`). Add `--label prd-issue` to every child issue created.

After creating each issue, set its GitHub Issue Type to "Feature" using the GraphQL API. First look up the Feature type ID and the issue node ID, then call the `updateIssue` mutation:

```bash
# Get the Feature type ID (do this once before creating issues)
FEATURE_TYPE_ID=$(gh api graphql -f query='{ repository(owner:"{owner}", name:"{repo}") { issueTypes(first:10) { nodes { id name } } } }' --jq '.data.repository.issueTypes.nodes[] | select(.name=="Feature") | .id')

# After each issue is created, get its node ID and set the type
ISSUE_ID=$(gh api graphql -f query='{ repository(owner:"{owner}", name:"{repo}") { issue(number:ISSUE_NUM) { id } } }' --jq '.data.repository.issue.id')
gh api graphql -f query='mutation { updateIssue(input: { id: "'"$ISSUE_ID"'", issueTypeId: "'"$FEATURE_TYPE_ID"'" }) { issue { id } } }'
```

<github-issue-template>
## Parent PRD

#<prd-issue-number>

## What to build

A concise description of this vertical slice. Describe the end-to-end behavior, not layer-by-layer implementation. Reference specific sections of the parent PRD rather than duplicating content.

## Acceptance criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] Criterion 3

## Blocked by

- Blocked by #<issue-number> (if any)

Or "None - can start immediately" if no blockers.

## User stories addressed

Link to the User Stories section of the parent PRD issue (e.g. `<issue-url>#user-stories`), then list the relevant story numbers:

- User story 3
- User story 7

</github-issue-template>

Do NOT close or modify the parent PRD issue.

#### Local mode

1. Create the child issues directory: `mkdir -p docs/prds/PRD-<N>`
2. For each approved slice, write a markdown file. Number sequentially starting at `001`:

**Filename:** `docs/prds/PRD-<N>/<NNN>-<kebab-slug>.md` (e.g., `001-setup-schema.md`)

**Format:**

```markdown
---
id: <NNN as integer, e.g. 1>
parent_prd: <N>
title: "[PRD-<N>] <slice title>"
status: open
type: <AFK or HITL>
labels: [prd-issue]
blocked_by: [<sibling issue ids, e.g. 1, 2>]
created: <YYYY-MM-DD>
---

## Parent PRD

[PRD-<N>](../PRD-<N>.md)

## What to build

A concise description of this vertical slice. Describe the end-to-end behavior, not layer-by-layer implementation. Reference specific sections of the parent PRD rather than duplicating content.

## Acceptance criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] Criterion 3

## Blocked by

<list sibling issue ids and titles, or "None - can start immediately">

## User stories addressed

- User story 3
- User story 7
```

3. Report all created file paths to the user.

Do NOT modify the parent PRD file.
