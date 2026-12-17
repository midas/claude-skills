---
name: gh-issues-tdd
description: Pick the highest-priority GitHub issue and implement it using TDD. Queries standalone issues labelled "ready" and PRD child issues (implicitly ready), prioritizes by severity (emergency > high > medium > low), skips issues labelled "dont-work" (and every child of a "dont-work" PRD), blocked, or code-complete, then delegates to /tdd. After TDD completes, creates a PR for standalone issues (/gh-pr-create) or checks if a PRD is fully code-complete and invokes /prd-close. Claims each issue with a hostname label so several machines can share one issue list without colliding. Use when user wants to grab the next issue, work the backlog, mentions "gh-issues-tdd", or wants to pick up ready work.
---

# GitHub Issues TDD

Find the highest-priority ready issue from the backlog and hand off to the `/tdd` skill.

## Arguments

None required. Optionally the user may pass label filters (e.g. `bug`, `feature-request`) to narrow the search.

The **last** argument may be a **mode**: `afk` (or `auto`) or `hitl` (default). When omitted, defaults to `hitl`.

- `hitl` — human-in-the-loop: confirm selections and ask questions as usual.
- `afk` / `auto` — autonomous: skip all confirmations, make decisions independently, and document each decision as a comment on the GitHub issue being worked (`gh issue comment <N> --body "..."`).

Examples: `/gh-issues-tdd afk`, `/gh-issues-tdd bug afk`, `/gh-issues-tdd hitl`

## Workflow

### 0. Announce mode

Print the resolved mode at the top of the response so the user knows what to expect:

- `hitl` → `**Mode: hitl** (human-in-the-loop — will confirm before acting)`
- `afk` → `**Mode: afk** (autonomous — skipping confirmations, documenting decisions on issues)`

### 1. Query candidate issues

Ensure the `ready` and `dont-work` labels exist (create if missing):

```
gh label create "ready" --description "Triaged and ready to be picked up" --color 0052CC 2>/dev/null || true
gh label create "dont-work" --description "Do not pick up — excluded from automated selection (applies to child issues too)" --color B60205 2>/dev/null || true
```

Set up this machine's claim label and discover every other machine's, per
[CLAIMS.md](CLAIMS.md). Cache `MACHINE` and `CLAIM_LABELS` for the whole invocation:

```
MACHINE="$(hostname -s)"
gh label create "$MACHINE" --description "Machine claim — work claimed by $MACHINE" --color 5319E7 2>/dev/null || true
CLAIM_LABELS=$(gh label list --limit 200 --json name,description --jq '[.[] | select(.description | startswith("Machine claim")) | .name]')
```

Fetch issues from three sources:

**Standalone issues** — must have the `ready` label:
```
gh issue list --label "ready" --state open --json number,title,body,labels --limit 50
```

**PRD child issues** — implicitly ready (no `ready` label required). Query all open issues with the `prd-issue` label:
```
gh issue list --label "prd-issue" --state open --json number,title,body,labels --limit 50
```

**Childless PRDs** — PRDs with the `ready` label that have no child issues. Query open issues with both `prd` and `ready` labels:
```
gh issue list --label "prd" --label "ready" --state open --json number,title,body,labels --limit 50
```
For each, verify it has no child issues (no open `prd-issue` issues whose title starts with `[PRD-<N>]`). If it has children, exclude it — use `/prd-tdd` instead. Childless `ready` PRDs are simple enough to implement directly.

Merge all result sets (deduplicate by issue number) into a single candidate list.

### 2. Exclude ineligible issues

**Don't work** (check this **first** — it short-circuits every other check): Remove any issue that is marked off-limits. An issue is off-limits if **either**:

- The issue itself carries the `dont-work` label, **or**
- Its **parent PRD** carries the `dont-work` label — i.e. the issue body has a `## Parent PRD` section referencing `#<parent_number>` and that parent is labelled `dont-work`. `dont-work` on a PRD is **inherited by every child issue**, exactly the way severity is inherited in step 3.

Resolve the parent's labels with the **same cached** lookup used in step 3 (one call per unique parent number, reused for both the `dont-work` check and severity inheritance):

```
gh issue view <parent_number> --json labels --jq '[.labels[].name]'
```

Never expand the search to recover an excluded issue: an off-limits issue and its children are simply not part of the backlog. Do not comment on them, do not create branches for them, and do not mention them as candidates. If the exclusion removes the only remaining candidates, treat it as **no eligible issues** and go to step 11.

Report the count of issues excluded by `dont-work` (e.g. `Excluded 3 issue(s) labelled dont-work (or whose parent PRD is)`) so the skip is visible rather than silent.

**Claimed by another machine**: Remove any issue reserved by a different machine. An issue is off-limits if **either**:

- Its own labels intersect `CLAIM_LABELS` with a name other than `$MACHINE`, **or**
- It is a **child issue** whose **parent PRD** carries a foreign claim — a claimed PRD is worked
  start-to-finish by one machine, so its whole subtree is reserved.

Resolve the parent's claim from the **same cached** parent-label lookup already used for `dont-work`
and severity — one fetch per unique parent, three checks off it.

Your **own** claims are not exclusions: an issue labelled `$MACHINE` is this machine's in-flight work
and should be resumed. Child issues are never claimed directly (see [CLAIMS.md](CLAIMS.md)), so a
child is eligible when its parent is unclaimed *or* claimed by `$MACHINE`.

**Retain the claim set you computed here** for each surviving candidate — step 6.6 consumes it as
`PRE_CLAIMS` to tell an established claim apart from a concurrent one. Do not re-fetch it.

Report the count skipped this way (e.g. `Excluded 4 issue(s) claimed by other machines`) so the
contention is visible rather than silent.

**Blocked**: Remove any issue whose body contains a `## Blocked by` section with unchecked items (`- [ ]`). An issue is **not blocked** if:
- It has no `## Blocked by` section, OR
- All items under `## Blocked by` are checked (`- [x]`)

**Already done**: Also exclude issues that have the `code-complete` or `test-plan` label.

**Unstarted dependency**: Remove any issue whose `## Depends on` (resolved per step 6.5 — read from the **parent PRD** for child issues) references a dependency that is **open and has no branch yet** — there is nothing to stack on until that dependency is started. A dependency that is already merged to `main`, or that already has a branch, does *not* exclude the issue; it determines the base branch in step 6.5.

### 3. Resolve severity for each candidate

**Standalone issues**: Use the severity label directly from the issue itself.

**PRD child issues** (has `## Parent PRD` referencing `#<parent_number>`): The child issue does not carry its own severity label — inherit it from the parent PRD. Reuse the parent-label cache populated in step 2 (one fetch per unique parent number, shared across siblings, to avoid redundant API calls):

```
gh issue view <parent_number> --json labels --jq '[.labels[].name]'
```

Extract the severity label (`emergency`, `high`, `medium`, or `low`) from the parent's labels. If the parent has no severity label, treat the child as no-severity.

### 4. Sort by severity

Sort all candidates by their resolved severity, highest first:

1. `emergency`
2. `high`
3. `medium`
4. `low`
5. No severity label (lowest)

Within the same severity, break ties in this order:

1. Work already claimed by `$MACHINE` (finish what this machine started — this is what keeps a
   multi-child PRD moving on one machine instead of spreading across the fleet)
2. Lowest issue number (oldest first)

Severity still dominates: an `emergency` unclaimed issue outranks a `low` issue you already hold.

### 5. Apply optional label filter

If the user passed additional label filters, narrow results to issues that also carry those labels.

### 6. Confirm with user

**`hitl` mode (default):**

Show the user:
- The selected issue number, title, severity, and labels
- A brief body summary (first 3 lines or acceptance criteria)
- How many ready issues remain (including this one)

Ask: "Ready to start TDD on this issue?"

**`afk` mode:**

Skip the confirmation. Instead, comment on the selected issue:

```
gh issue comment <N> --body "**Auto-picked** (afk mode): Starting TDD on this issue. Severity: \`<severity>\`. <remaining> ready issues in backlog."
```

Then proceed immediately to the next step.

### 6.5. Resolve the base branch (stacked dependencies)

By default, work branches off `main`. If the selected issue declares dependencies, it must instead be **stacked** on top of the dependency's branch, so the dependent work builds on the unmerged dependency rather than `main`.

This `BASE` controls **only the branch this work is built on** (and what it rebases onto while the dependency is still unmerged). The **PR is always opened against `main`** — the dependency PR is merged to `main` first, and once it lands, rebasing this branch onto `main` yields a clean diff for review.

**Where to read `## Depends on`:** the dependency applies to the branch the work lands on.
- **Standalone issue** → read the selected issue's own body.
- **PRD child issue** (`## Parent PRD` → `#P`) or **direct/childless PRD** → read the **parent PRD's** body (`#P`, or the PRD issue itself). The dependency belongs to the shared `feat/prd-<P>/…` branch, so all of the PRD's children inherit it. (This is why declaring `## Depends on` on a child issue is unnecessary — and why a PRD that stacks on another must declare it on the PRD, not its children.)

Parse that body for a `## Depends on` section. Each line references one issue, e.g.:

```
## Depends on

- #12
```

If there is no `## Depends on` section, set `BASE=main` and continue.

Otherwise, for each referenced dependency `#D` (check merge state **first** so a leftover branch on an already-merged dependency doesn't mislead you):

1. `gh issue view <D> --json state,stateReason`.
   - **CLOSED** (completed/merged) → its code is already in `main`; it contributes nothing to the base. Ignore any leftover branch.
2. If **OPEN** and labelled `dont-work` → the dependency will never be merged, so nothing can be stacked on it. **Skip the selected issue** (it is unworkable until the dependency is unblocked) and report why, then pick the next candidate.
3. If **OPEN** and not `dont-work`, look for its branch: `git branch -a | grep -E '(feat|fix)/<D>/|feat/prd-<D>/'`.
   - **Branch exists** → an active, unmerged dependency and a stack-base candidate (use the branch name without any `remotes/origin/` prefix).
   - **No branch** → not started; step 2 should already have excluded this issue. If it reaches here, **skip** and report.

Resolve `BASE`:
- One or more dependencies have an active branch → `BASE` = that branch. A correct stack is linear; if several match, pick the most recently updated and note it.
- Otherwise (all dependencies merged) → `BASE=main`.

Carry `BASE` through every downstream invocation below via `--base <BASE>`. When `BASE` is `main`, this is equivalent to the previous behavior.

### 6.6. Claim the work

Reserve the work before handing off. `TARGET` is the issue to reserve — the standalone issue, the
childless PRD, or for a **child issue** its **parent PRD** (never the child itself).

You already read `TARGET`'s claim set in step 2 (the eligibility check). Call it `PRE_CLAIMS` and
branch on the three states from [CLAIMS.md](CLAIMS.md#reading-a-claim-the-three-states):

**`PRE_CLAIMS` is exactly `$MACHINE`** — already mine (the normal case for children 2..n of a PRD
this machine already owns). **No API call, no sleep, no verify.** Continue to step 7.

**`PRE_CLAIMS` is empty** — acquire it:

```
gh issue edit <TARGET> --add-label "$MACHINE"
sleep 2
gh issue view <TARGET> --json labels --jq '[.labels[].name]'
```

Intersect the re-read labels with `CLAIM_LABELS` to get `POST_CLAIMS`:

- **Exactly `$MACHINE`** → acquired. Continue to step 7.
- **A foreign name not in `PRE_CLAIMS`** → genuine race. Lowest hostname alphabetically wins.
  - You win → continue to step 7, noting the contention in your report.
  - You lose → `gh issue edit <TARGET> --remove-label "$MACHINE"`, exclude this issue for the rest of
    this invocation, and **return to step 4** for the next-highest-priority candidate. Do not fall
    through to step 7.

**`PRE_CLAIMS` holds a foreign name** — step 2 should already have excluded this issue. If you reach
here, do **not** add your label; treat it as ineligible, report the holder, and return to step 4.
An established claim is never contested — see
[CLAIMS.md](CLAIMS.md#path-b--no-claim-is-present-so-acquire-one) for why the tie-break must not
apply to it.

This step comes **after** step 6.5 deliberately: dependency resolution can disqualify the issue, and
claiming work you are about to skip would strand the label.

Claims are **never released automatically** — not at PR creation, not at merge. The only removal is
the losing side of a race above. Permanence is what keeps a partially-built PRD reserved to this
machine; see [CLAIMS.md](CLAIMS.md#release) for the manual escape hatch.

### 7. Hand off to TDD

Once confirmed (or auto-confirmed in `afk` mode), invoke the `/tdd` skill with the selected issue number, **propagating the mode and the resolved base**:

```
/tdd <issue_number> <mode> --base <BASE>
```

The `/tdd` skill natively detects whether an issue is a PRD child (via `## Parent PRD` in the body). If it is, `/tdd` will use/create the correct PRD feature branch (`feat/prd-<N>/...`). If not, it creates a standalone branch. No special routing is needed — always delegate to `/tdd`.

### 8. Post-completion (ONE issue only — do NOT loop)

**IMPORTANT**: This skill processes exactly ONE issue per invocation. After post-completion routing, report the result and proceed to the ralph sentinel. Do NOT loop back to pick the next issue. The user handles looping externally.

After `/tdd` finishes (the issue is now labelled `code-complete`), route based on issue type:

**Standalone issue** (no `## Parent PRD` in body, no `prd` label):

Invoke `/gh-pr-create <issue_number> <mode> --base <BASE>` to open the PR. The PR always targets `main`; `--base` here is the **build base** (what the work is stacked on), used only to annotate the PR body and warn about merge order when `BASE` is not `main`.

**Direct PRD** (`prd` label, no children — worked directly):

Invoke `/prd-close <issue_number> <mode> --base <BASE>` to create the merge PR. Since there are no child issues, `/prd-close` will see the PRD itself is code-complete and proceed.

**PRD child issue** (has `## Parent PRD` referencing `#<parent_number>`):

1. Fetch all child issues for the parent PRD. Use the GraphQL API to find cross-referenced issues, or query by label:
   ```
   gh issue list --label "prd-issue" --state all --json number,title,labels,body --limit 100
   ```
   Filter to issues whose body contains `## Parent PRD` referencing `#<parent_number>`.

2. Exclude issues with the `test-plan` label — these are not implementation work.

3. Check if **every** remaining sibling has the `code-complete` label.

4. If **all siblings are code-complete** → invoke `/prd-close <parent_number> <mode> --base <BASE>` to create the merge PR.

5. If **not all complete** → report which siblings still need work. Do not create a PR (the PRD feature branch accumulates commits until all children are done).

### 9. Issue commentary

**In `afk` mode**, you are free to comment on the issue being worked (`gh issue comment <N> --body "..."`) at any point during the workflow when you have something useful to share. Use your judgement — examples include:

- Design decisions you made and why
- Unexpected complications or edge cases you encountered
- Test coverage notes
- Anything that would help a human reviewer understand the work

Do not comment on other issues — only the one currently being worked.

### 10. Summary comment

Before outputting the ralph sentinel, post a final summary comment on the issue being worked:

```
gh issue comment <N> --body "**Ralph summary**: <concise summary of what was done, what was committed, any PRs created, and any issues encountered>"
```

If no issue was worked (no eligible issues found), skip this step.

### 11. Ralph sentinel

**CRITICAL**: The very last text you output — after all other reporting, summaries, and status messages — must be the sentinel below on its own line. Nothing may follow it.

After completing the full workflow (post-completion routing finished), or if **no eligible issues** were found in step 2, end your entire response with:

```
<ralph>DONE</ralph>
```

This must be your **final output**. Do not add summaries, sign-offs, or any other text after it.
