---
name: prd-create-issue
description: Create a bug, cleanup, or oversight issue for a PRD that already has implementation issues. Supports both GitHub issues and local file artifacts. Use when user finds a bug, oversight, or cleanup need during PRD implementation, or mentions "file an issue", "create issue", or "found a bug" in a PRD context.
---

# PRD Create Issue

Create issues for bugs, cleanups, or oversights discovered during PRD implementation.

## Mode Detection

Determine whether the project uses GitHub:

```bash
gh repo view &>/dev/null 2>&1
```

- **GitHub mode**: Command succeeds — use `gh` CLI.
- **Local mode**: Command fails — write artifacts to `docs/prds/PRD-<N>/`.

## Process

### 1. Detect parent PRD

Check the current branch name for `feat/prd-<N>/`:

```bash
git branch --show-current
```

If on a PRD branch, extract the parent PRD number. Otherwise, ask the user for it.

**GitHub mode**: Fetch the parent PRD for context: `gh issue view <prd-number>`

**Local mode**: Read the parent PRD file: `docs/prds/PRD-<N>.md`

### 2. Gather context

Ask the user:

- **What happened?** — describe the bug, oversight, or cleanup need
- **Type** — `bug`, `cleanup`, or `oversight`
  - **bug**: something is broken or behaves incorrectly
  - **cleanup**: tech debt, dead code, or messiness introduced during implementation
  - **oversight**: a gap in the original PRD — missing behavior, edge case, or integration point
- **Severity** — does this block current work or can it be picked up later?

If the user already provided this context in conversation, don't re-ask — extract it.

### 3. Explore the codebase

If needed, explore the relevant code to understand the problem and draft precise acceptance criteria. Reference specific files and line numbers in the issue body.

### 4. Create the issue

#### GitHub mode

Ensure labels exist (create if missing):

```bash
gh label create "bug" --description "Something is broken" --color d73a4a 2>/dev/null || true
gh label create "cleanup" --description "Tech debt or messiness to address" --color fbca04 2>/dev/null || true
gh label create "oversight" --description "Gap in original PRD spec" --color 1d76db 2>/dev/null || true
```

Create the issue with `gh issue create`:

**Title convention:** `[PRD-<number>] <short description>` — same prefix as planned issues.

<github-issue-template>
## Parent PRD

#<prd-issue-number>

## Type

`bug` | `cleanup` | `oversight`

## What happened

Concise description of the problem. Reference specific files, line numbers, or behaviors. Include how it was discovered if relevant.

## Acceptance criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] Criterion 3

## Blocked by

- Blocked by #<issue-number> (if any)

Or "None — can start immediately"

</github-issue-template>

Apply the appropriate label:

```bash
gh issue create --title "[PRD-<N>] ..." --label "<type>" --body "..."
```

#### Local mode

1. Determine the next issue number by scanning existing files in `docs/prds/PRD-<N>/`:
   ```bash
   ls docs/prds/PRD-<N>/*.md 2>/dev/null | sed 's/.*\/\([0-9]*\)-.*/\1/' | sort -n | tail -1
   ```
   Increment the highest number (or start at `001` if none exist).

2. Write the issue file to `docs/prds/PRD-<N>/<NNN>-<kebab-slug>.md`:

```markdown
---
id: <NNN as integer>
parent_prd: <N>
title: "[PRD-<N>] <short description>"
status: open
type: AFK
labels: [<type>]
blocked_by: []
created: <YYYY-MM-DD>
---

## Parent PRD

[PRD-<N>](../PRD-<N>.md)

## Type

`<bug|cleanup|oversight>`

## What happened

Concise description of the problem. Reference specific files, line numbers, or behaviors. Include how it was discovered if relevant.

## Acceptance criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] Criterion 3

## Blocked by

None — can start immediately
```

### 5. Report back

**GitHub mode**: Print the new issue number and URL so the user can immediately start a `/tdd` session against it.

**Local mode**: Print the new file path so the user can immediately start a `/tdd` session against it.
