---
name: local-issues-tdd
description: Pick the highest-priority local issue and implement it using TDD. Scans docs/issues/ for standalone issues and docs/prds/PRD-*/ for PRD child issues, prioritizes by severity, skips blocked or code-complete issues, then delegates to /tdd. Use when user wants to grab the next local issue, work the local backlog, mentions "local-issues-tdd", or wants to pick up ready work in a non-GitHub project.
---

# Local Issues TDD

Find the highest-priority ready issue from local file artifacts and hand off to the `/tdd` skill.

## Arguments

None required. Optionally the user may pass label filters (e.g. `bug`, `feature-request`) to narrow the search.

The **last** argument may be a **mode**: `afk` (or `auto`) or `hitl` (default). When omitted, defaults to `hitl`.

- `hitl` — human-in-the-loop: confirm selections and ask questions as usual.
- `afk` / `auto` — autonomous: skip all confirmations, make decisions independently, and append decisions to a `## TDD Notes` section in the issue file being worked.

Examples: `/local-issues-tdd afk`, `/local-issues-tdd bug afk`, `/local-issues-tdd hitl`

## Workflow

### 0. Announce mode

Print the resolved mode at the top of the response so the user knows what to expect:

- `hitl` → `**Mode: hitl** (human-in-the-loop — will confirm before acting)`
- `afk` → `**Mode: afk** (autonomous — skipping confirmations, documenting decisions in issue files)`

### 1. Scan for candidate issues

Scan two locations for local issue files:

**Standalone issues** in `docs/issues/`:
```bash
ls docs/issues/*.md 2>/dev/null
```

**PRD child issues** across all PRDs:
```bash
ls docs/prds/PRD-*//*.md 2>/dev/null
```

For each file found, read the YAML frontmatter to extract: `id`, `title`, `status`, `labels`, `severity` (standalone), `blocked_by`, `parent_prd` (PRD children).

### 2. Exclude ineligible issues

Remove issues where:

- **Already done**: `status` is `code-complete` or `closed`
- **Test plan**: `labels` contains `test-plan`
- **Blocked**: `blocked_by` is non-empty AND any referenced sibling issue is not yet `code-complete` or `closed`. To check: for each id in `blocked_by`, find the sibling issue file in the same directory and check its `status`.

### 3. Resolve severity for each candidate

**Standalone issues**: Use the `severity` field directly from frontmatter.

**PRD child issues** (has `parent_prd` field): The child issue does not carry its own severity. Read the parent PRD file (`docs/prds/PRD-<N>.md`) and check if it has a `severity` field in frontmatter. If not, treat as no-severity. Cache parent severity across siblings to avoid redundant reads.

### 4. Sort by severity

Sort all candidates by their resolved severity, highest first:

1. `emergency`
2. `high`
3. `medium`
4. `low`
5. No severity (lowest)

Within the same severity, prefer the **lowest id** (oldest first). When comparing across standalone and PRD issues, PRD children sort by `parent_prd` then `id`.

### 5. Apply optional label filter

If the user passed additional label filters, narrow results to issues whose `labels` frontmatter contains those labels.

### 6. Confirm with user

**`hitl` mode (default):**

Show the user:
- The selected issue file path, title, severity, and labels
- A brief summary (first 3 lines of "What to build" or acceptance criteria)
- How many ready issues remain (including this one)
- Whether this is a standalone issue or PRD child (and which PRD)

Ask: "Ready to start TDD on this issue?"

**`afk` mode:**

Skip the confirmation. Append a note to the issue file:

```markdown
## TDD Notes

**Auto-picked** (afk mode): Starting TDD. Severity: `<severity>`. <remaining> ready issues in backlog.
```

Then proceed immediately to the next step.

### 7. Hand off to TDD

Once confirmed (or auto-confirmed in `afk` mode), invoke the `/tdd` skill with the selected issue file path, **propagating the mode**:

```
/tdd <file_path> <mode>
```

The `/tdd` skill detects whether an issue is a PRD child (via `parent_prd` in frontmatter) or standalone (file in `docs/issues/`). It handles branch setup, implementation, and status updates.

### 8. Post-completion (ONE issue only — do NOT loop)

**IMPORTANT**: This skill processes exactly ONE issue per invocation. After post-completion routing, report the result and proceed to the ralph sentinel. Do NOT loop back to pick the next issue.

After `/tdd` finishes (the issue file now has `status: code-complete`), route based on issue type:

**Standalone issue** (file in `docs/issues/`):

Report the issue as code-complete. The feature branch is ready for the user to create a PR manually or merge.

**Direct PRD** (file is `docs/prds/PRD-<N>.md`, no children):

Invoke `/prd-close PRD-<N> <mode>` to finalize the PRD.

**PRD child issue** (has `parent_prd` in frontmatter):

1. Read all sibling issue files in `docs/prds/PRD-<parent_prd>/`.
2. Exclude issues with `test-plan` in labels.
3. Check if **every** remaining sibling has `status: code-complete` or `status: closed`.
4. If **all siblings are code-complete** → invoke `/prd-close PRD-<parent_prd> <mode>`.
5. If **not all complete** → report which siblings still need work.

### 9. Summary

Before outputting the ralph sentinel, print a concise summary of what was done: the issue worked, the branch, any commits, and any follow-up actions triggered.

### 10. Ralph sentinel

**CRITICAL**: The very last text you output — after all other reporting, summaries, and status messages — must be the sentinel below on its own line. Nothing may follow it.

After completing the full workflow (post-completion routing finished), or if **no eligible issues** were found in step 2, end your entire response with:

```
<ralph>DONE</ralph>
```

This must be your **final output**. Do not add summaries, sign-offs, or any other text after it.
