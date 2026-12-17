---
name: gh-create-issue
description: Create a standalone GitHub issue (not tied to a PRD) labelled as feature-request or bug with a severity level. Use when the user wants to file a new issue, report a bug, or request a feature that is not part of an existing PRD.
---

# GitHub Create Issue

File standalone GitHub issues for bugs or feature requests that are not tied to an open PRD.

## Process

### 1. Gather context

Ask the user (skip anything already provided in conversation):

- **What?** — describe the bug or feature request
- **Type** — `bug` or `feature-request`
  - **bug**: something is broken or behaves incorrectly
  - **feature-request**: a new capability or enhancement
- **Severity** — `critical`, `high`, `medium`, or `low`
  - **critical**: blocks users or causes data loss
  - **high**: significant impact, needs attention soon
  - **medium**: noticeable but has workarounds
  - **low**: minor annoyance or nice-to-have
- **Depends on?** — does this build on another **open** issue or PRD whose work is on a separate branch that hasn't merged yet? If so, capture the number(s). Leave empty if none. This is for stacking on independent work, not PRD child-issue ordering (which uses `## Blocked by`).

### 2. Explore the codebase (if needed)

For bugs, explore relevant code to understand the problem and draft precise acceptance criteria. Reference specific files and line numbers in the issue body.

For feature requests, skim related areas to provide useful context in the issue.

### 3. Create the issue

Ensure labels exist (create if missing):

```bash
gh label create "bug" --description "Something is broken" --color d73a4a 2>/dev/null || true
gh label create "feature-request" --description "New capability or enhancement" --color 0e8a16 2>/dev/null || true
gh label create "critical" --description "Blocks users or causes data loss" --color b60205 2>/dev/null || true
gh label create "high" --description "Significant impact, needs attention soon" --color d93f0b 2>/dev/null || true
gh label create "medium" --description "Noticeable but has workarounds" --color fbca04 2>/dev/null || true
gh label create "low" --description "Minor annoyance or nice-to-have" --color c5def5 2>/dev/null || true
```

Create the issue with `gh issue create`:

**Issue template:**
```
## Type

`bug` | `feature-request`

## Severity

`critical` | `high` | `medium` | `low`

## Description

Concise description of the problem or requested feature. Reference specific files, line numbers, or behaviors where relevant.

## Depends on

Include this section **only if** this issue builds on another open issue or PRD whose work is on a separate, unmerged branch — list each as `- #<number>` to stack this branch on it. **Omit it entirely when there is no such dependency.** (Not for PRD child-issue ordering — that uses `## Blocked by`.)

## Acceptance criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] Criterion 3
```

Apply both the type and severity labels:

```bash
gh issue create --title "<short description>" --label "<type>,<severity>" --body "..."
```

### 4. Report back

Print the new issue number and URL.
