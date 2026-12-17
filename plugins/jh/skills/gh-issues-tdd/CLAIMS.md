# Machine Claims

Canonical protocol for letting **multiple machines work one shared GitHub issue list** without
stepping on each other. Referenced by `/gh-issues-tdd`, `/prd-tdd`, `/prd-close`, and
`/gh-pr-create`. This file is the single source of truth — those skills carry only the short rule
they need and defer here.

Local mode (`docs/issues/`, `docs/prds/`) has no shared list and therefore **no claims**. Skip all
of this when `gh repo view` fails.

## The claim label

A claim is a label whose **name is the claiming machine's short hostname**:

```bash
MACHINE="$(hostname -s)"     # e.g. dev-laptop-1
```

Because the name carries no prefix, the label's **description** is what identifies it as a claim.
Every claim label's description **must** begin with the sentinel `Machine claim`. Create yours
idempotently before any claim work:

```bash
gh label create "$MACHINE" \
  --description "Machine claim — work claimed by $MACHINE" \
  --color 5319E7 2>/dev/null || true
```

Never hardcode a list of machine names. Discover every claim label from the sentinel, **once per
invocation**, and cache it as `CLAIM_LABELS`:

```bash
CLAIM_LABELS=$(gh label list --limit 200 --json name,description \
  --jq '[.[] | select(.description | startswith("Machine claim")) | .name]')
```

## What gets claimed

| Issue kind | Claimed? |
|---|---|
| Standalone issue | **Yes** — claim the issue itself |
| PRD parent (with children) | **Yes** — claim the parent |
| PRD parent (childless, worked directly) | **Yes** — claim the parent |
| PRD **child** issue | **No** — inherits the parent's claim |

A PRD is worked start-to-finish by **one** machine. Claiming the parent reserves the entire subtree,
so child issues are never tagged. This is the same inheritance shape as `dont-work`, and it resolves
through the **same cached parent-label lookup** — one `gh issue view <parent> --json labels` per
unique parent, reused for `dont-work`, severity, and claims alike.

## Reading a claim: the three states

An issue's claim set is the intersection of its labels with `CLAIM_LABELS`. There are exactly three
states, and **every** skill that touches an issue must branch on them:

| State | Claim set | Meaning | At selection | At claim time |
|---|---|---|---|---|
| **Unclaimed** | empty | free | eligible | **acquire** — see Path B |
| **Mine** | exactly `$MACHINE` | this machine's in-flight work | eligible, **resume** | **no-op** — see Path A |
| **Foreign** | any other name | another machine owns it | **exclude** | never — see Path C |

For a **child issue**, read the state off its **parent PRD**, not the child.

More than one foreign name in the set means a past collision was left unresolved — treat it as
foreign and report it for manual cleanup.

## Path A — a claim is already present and it is mine

Nothing to do. **Make no API call**, do not re-add the label, do not sleep, do not verify. Proceed
straight to the work.

This is the common path on every invocation after the first for a multi-child PRD: the parent was
claimed when child 1 was picked up, and children 2..n simply find the claim already theirs. Re-adding
an existing label would be harmless, but skipping it keeps each loop iteration two seconds shorter
and one API call lighter.

## Path B — no claim is present, so acquire one

Labels have no compare-and-swap, so two machines can add their label in the same second. Acquire,
then verify.

`TARGET` is the issue to reserve — the standalone issue, the childless PRD, or for a **child issue**
its **parent PRD** (never the child itself).

**Record `PRE_CLAIMS`** — the claim set you read *before* acquiring. On the selection path this is
already in hand from the eligibility check; it must be **empty** to be on Path B at all.

```bash
# 1. stake the claim
gh issue edit <TARGET> --add-label "$MACHINE"

# 2. let any competitor's write land
sleep 2

# 3. re-read
gh issue view <TARGET> --json labels --jq '[.labels[].name]'
```

Intersect the re-read labels with `CLAIM_LABELS` to get `POST_CLAIMS`, then classify:

- **`POST_CLAIMS` is exactly `$MACHINE`** → acquired. Proceed.
- **`POST_CLAIMS` contains a foreign name that was NOT in `PRE_CLAIMS`** → a genuine race; that
  machine claimed inside your window. Apply the tie-break: the **alphabetically lowest** hostname
  among the concurrent claims wins (`sort | head -1`).
  - You win → proceed, and note the contention in your report.
  - You lose → release and step aside:
    ```bash
    gh issue edit <TARGET> --remove-label "$MACHINE"
    ```
    Exclude this issue for the rest of the invocation and select the next candidate.
- **`POST_CLAIMS` contains a foreign name that WAS in `PRE_CLAIMS`** → not a race at all; you
  misread eligibility and are about to trample an established claim. **Release your label
  unconditionally and back off** — no tie-break, regardless of alphabetical order.

That last rule is the one that matters most. The tie-break exists **only** to settle claims made
concurrently, when both machines are still running the verify and will both honour the outcome. A
machine that claimed in an earlier invocation is no longer watching, so winning a sort against it
would silently steal work already in progress. **Established claims are never contested.**

Never skip the verify. A claim that was never re-read is not a claim.

## Path C — a claim is present and it is foreign

Never acquire. Never add your label alongside it. Depending on the caller:

- **Selection** (`/gh-issues-tdd`) → exclude the issue, and every child of it if it is a PRD.
- **A skill invoked directly on it** (`/prd-tdd`, `/prd-close`, `/gh-pr-create`) → `afk` aborts and
  reports the holder; `hitl` stops and asks for explicit confirmation.

Do not comment on a foreign-claimed issue, create branches for it, push to its branch, or open a PR
for it. Its branch may hold unpushed commits on the owning machine, and a force-push would destroy
them.

## Release

**Claims are never released automatically.** They are permanent provenance: the label stays on the
issue through PR creation, merge, and closure, recording which machine did the work.

The single exception is the losing side of a Path B race, which removes the label it just added
because it never held a real claim.

Permanence is safe because completed work is already excluded from selection by `code-complete`, and
it is what keeps a half-finished PRD reserved — if a machine dies after child 2 of 5, the PRD stays
claimed and no other machine adopts its `feat/prd-<N>/…` branch.

### Manual release

The only way an established claim comes off. Use it when a machine is genuinely gone or was retired:

```bash
gh issue edit <N> --remove-label "<dead-hostname>"
```

Nothing is ever stolen without a human deciding. Do not implement staleness heuristics — a long
single TDD run is indistinguishable from a dead machine, and guessing wrong puts two machines on one
branch.

To hand a PRD from one machine to another, remove the old claim and let the new machine claim it
normally via Path B.

### Renaming a machine

Claims made under the old hostname stay under the old label. Either rename the label
(`gh label edit <old> --name <new>`) or release the old claims by hand.
