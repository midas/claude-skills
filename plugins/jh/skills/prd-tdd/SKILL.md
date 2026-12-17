---
name: prd-tdd
description: Pick up the next incomplete child issue from a PRD and implement it using TDD. Supports both GitHub issues and local file artifacts. Claims the PRD with a hostname label so one machine owns it start-to-finish. Use when user wants to work on a PRD, mentions "prd-tdd", wants to grab the next PRD issue, or wants to implement a PRD issue-by-issue.
---

# PRD TDD

Pick the next incomplete child issue from a PRD and hand off to the `/tdd` skill.

## Mode Detection

Determine whether the project uses GitHub:

```bash
gh repo view &>/dev/null 2>&1
```

- **GitHub mode**: Command succeeds — use `gh` CLI.
- **Local mode**: Command fails — read artifacts from `docs/prds/`.

## Arguments

The user provides either:
- **GitHub mode**: A PRD GitHub issue number or URL (e.g. `42`, `#42`, or a full GitHub URL).
- **Local mode**: A PRD number or file path (e.g. `1`, `PRD-1`, or `docs/prds/PRD-1.md`).

## Workflow

### 1. Parse and fetch the PRD

#### GitHub mode

Extract the issue number. Fetch it:

```
gh issue view <number> --json number,title,labels,state,body
```

Confirm it has the `prd` label. Abort if not.

#### Claim guard (GitHub mode only)

A PRD is worked start-to-finish by **one** machine. Resolve its claim per `/gh-issues-tdd`'s [CLAIMS.md](../jh:gh-issues-tdd/CLAIMS.md):

```
MACHINE="$(hostname -s)"
CLAIM_LABELS=$(gh label list --limit 200 --json name,description --jq '[.[] | select(.description | startswith("Machine claim")) | .name]')
```

Intersect the PRD's labels with `CLAIM_LABELS`:

- **Foreign claim** → **abort**. Another machine owns this PRD and its entire child subtree; do not
  create branches, comment, or touch its `feat/prd-<N>/…` branch. Report which machine holds it.
- **Claimed by `$MACHINE`** → this is your PRD, continue.
- **Unclaimed** → continue; you will claim it in step 4.6.

Local mode has no shared list and therefore no claims — skip this guard entirely.

#### Local mode

Read the PRD file at `docs/prds/PRD-<N>.md`. Confirm frontmatter has `labels: [prd]` and `status: open`. Abort if not found or not a PRD.

### 2. Find child issues not yet code-complete

#### GitHub mode

Get the repo owner/name from `gh repo view --json owner,name`.

Query child issues using the GraphQL API:

```
gh api graphql -f query='{ repository(owner:"OWNER", name:"REPO") {
  issue(number: N) { timelineItems(first: 100, itemTypes: [CROSS_REFERENCED_EVENT]) {
    nodes { ... on CrossReferencedEvent { source { ... on Issue {
      number title state labels(first:10) { nodes { name } } } } } } } } } }'
```

Filter to issues whose title starts with `[PRD-N]`.

From those, exclude issues that:
- Have the `code-complete` label
- Have the `test-plan` label
- Are in `CLOSED` state

#### Local mode

List all files in `docs/prds/PRD-<N>/`:

```bash
ls docs/prds/PRD-<N>/*.md 2>/dev/null
```

For each file, read the YAML frontmatter. Exclude issues where:
- `status` is `code-complete` or `closed`
- `labels` contains `test-plan`

### 3. Pick the next issue (or work the PRD directly)

**If no child issues exist at all** (not just all complete — zero children found):

- **GitHub mode**: ...and the PRD has the `ready` label: The PRD is small enough to implement directly. Skip to step 4 and hand off to `/tdd` with the PRD issue number itself.
- **Local mode**: The PRD has no child issue files in its directory. Skip to step 4 and hand off to `/tdd` with the PRD file path itself.

**Otherwise**, sort remaining child issues by id ascending. Select the **lowest-numbered** issue.

If child issues exist but all are complete, report that all child issues are code-complete and suggest running `/prd-close <number>`.

### 4. Confirm with user

Show the user:
- The PRD title and number
- The selected issue (number/title, or "working PRD directly" if no children)
- How many issues remain (including this one), or "single-issue PRD" if working directly

Ask: "Ready to start TDD on this issue?"

### 4.5. Resolve the base branch (stacked dependencies)

Read the **PRD issue's** `## Depends on` section (its child issues inherit it — the dependency applies to the shared `feat/prd-<N>/…` branch). For each referenced dependency `#D`, checking merge state first:

- **CLOSED**/merged → already in `main`; contributes nothing.
- **OPEN** with a branch (`(feat|fix)/<D>/…` or `feat/prd-<D>/…`) → that branch is the base.
- **OPEN** with no branch → the dependency is unstarted; **stop** and report that `#D` must be started first.

Set `BASE` to the active dependency branch, or `main` when there is no dependency / all are merged. This is the **branch the work is built on**; the merge PR is still opened against `main` (the dependency PR merges first, then this branch is rebased onto `main`). See `/gh-issues-tdd` step 6.5 for the canonical rule.

### 4.6. Claim the PRD (GitHub mode)

Child issues are **never** claimed — the parent claim reserves the whole subtree. Using the claim set
read in step 1, branch on the three states from
`/gh-issues-tdd`'s [CLAIMS.md](../jh:gh-issues-tdd/CLAIMS.md#reading-a-claim-the-three-states):

**Already exactly `$MACHINE`** — the usual case when returning to a PRD this machine owns. **No API
call, no sleep, no verify.** Continue to step 5.

**Unclaimed** — acquire it:

```
gh issue edit <PRD number> --add-label "$MACHINE"
sleep 2
gh issue view <PRD number> --json labels --jq '[.labels[].name]'
```

Intersect with `CLAIM_LABELS`:

- **Exactly `$MACHINE`** → acquired. Continue to step 5.
- **A foreign name that was not there before** → genuine race; lowest hostname alphabetically wins.
  If that is not `$MACHINE`, run `gh issue edit <PRD number> --remove-label "$MACHINE"` and
  **abort** — the other machine owns this PRD now.

**Foreign** — the step 1 guard should already have aborted. Do **not** add your label alongside it;
abort and report the holder. Established claims are never contested.

Claims are **never released automatically**, which is what keeps a partially-built PRD reserved to
this machine across many `/prd-tdd` invocations.

### 5. Hand off to TDD

Once confirmed, invoke the `/tdd` skill, propagating the resolved base:

- **GitHub mode**: Pass the selected GitHub issue number, plus `--base <BASE>`.
- **Local mode**: Pass the selected local issue file path (e.g., `docs/prds/PRD-1/001-setup-schema.md`), plus `--base <BASE>`.

The TDD skill handles everything from branch setup through implementation.
