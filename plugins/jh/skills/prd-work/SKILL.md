---
name: prd-work
description: Works one PRD's child issues to completion and opens its merge PR, in worktrees of its own (removed afterwards) so other sessions can work the same repository at once. Serial by default (one worktree, each ready child through /jh:tdd in turn); `parallel` plans lanes, gives each lane a worktree and a background subagent, and orchestrates them. Pauses on HITL issues for the human steps. Use when the user wants to work through, finish, or drive a specific PRD, says "prd-work", or names a PRD to complete.
---

# PRD Work

Drive **one** PRD's child issues to code-complete, open the PRD's merge PR, and clean up after itself. Merging is `/jh:prd-merge`'s job, run later by the user. Never pick work from the wider backlog; that is `/jh:gh-issues-tdd`, built for `bin/ralph`.

## Quick start

```
/jh:prd-work 550                  # serial, afk: one worktree, children in order, ends with the PR open
/jh:prd-work 550 hitl             # /jh:tdd stops for plan approval on every child
/jh:prd-work 550 parallel         # lanes: a worktree and a subagent each (lane count planned)
/jh:prd-work 550 parallel:3       # at most 3 lanes
```

- **Mode** is `afk` unless the user wrote `hitl`. Pass it to `/jh:tdd` explicitly every time, because `/jh:tdd`'s own default is `hitl`. In `afk`, don't present plans or ask before writing code; `/jh:tdd` posts its plan as an issue comment. Both modes still pause on **HITL issues** (step 3).
- **Strategy** is `serial` unless the user wrote `parallel` (or `parallel:<max lanes>`).
- **Tests:** targeted per child (the touched modules' tests, their direct callers', and any test that locks a list the change edits: permissions, roles, enums), plus `mix compile --force --warnings-as-errors` before every commit. The **full** suite runs once, in step 4.

## Worktrees

This skill never switches the checkout it was started from. All work for the PRD happens in **managed worktrees** beside the repository, which is what lets several sessions work at once. A worktree lives until the PRD's PR is open; then the run removes it, its test database and its local branch, so nothing the run created outlives it. [WORKTREES.md](WORKTREES.md) has the conventions: where worktrees go, test databases, running commands there, and the safety rules. Read it before step 1's worktree item.

## Workflow

### 1. Set up (once)

- [ ] `gh repo view` resolves. If not, the active gh account is wrong: use `GH_TOKEN=$(gh auth token --user <account>)` for this session's commands rather than switching the global account.
- [ ] Fetch the PRD (`gh issue view <N>`); it must carry `prd`. Stop if it carries `dont-work`.
- [ ] **Claim** per [`jh:gh-issues-tdd/CLAIMS.md`](../jh:gh-issues-tdd/CLAIMS.md): foreign claim → stop and report the holder; unclaimed → acquire; already `$(hostname -s)` → continue.
- [ ] **Base:** resolve `BASE` from the PRD's `## Depends on` as `/jh:gh-issues-tdd` step 6.5 does (merged → `main`; open with a branch → that branch; open without one → stop, it must be started first).
- [ ] **PRD branch:** reuse `origin/feat/prd-<N>/*` if it exists. Otherwise create it on GitHub without checking it out here: `gh issue develop <N> --name feat/prd-<N>/<slug> --base <BASE>`.
- [ ] **Worktree(s):**
  - **serial:** `scripts/worktree.sh create prd-<N> <prd-branch> origin/<prd-branch> _prd<N>` (reused if it already exists).
  - **parallel:** plan the lanes and create one worktree per lane, per [PARALLEL.md](PARALLEL.md) steps 1–2.

### 2. Work the children

**parallel:** run [PARALLEL.md](PARALLEL.md) steps 3–4 (spawn and orchestrate the lanes) until every child is code-complete, then go to step 4.

**serial:** repeat until nothing is eligible:

1. List the PRD's children and pick the next one. [REFERENCE.md](REFERENCE.md) covers finding children, eligibility and HITL detection.
2. **HITL child** → step 3.
3. Otherwise announce it in one line (`Next: #N — title`) and run **`/jh:tdd <N> <mode> --base <BASE>`** in the PRD worktree, with these overrides:
   - **Step 0:** the PRD branch is already checked out in the worktree. Stay on it; don't check out anything anywhere else.
   - **Pre-commit:** skip the `cp config/*.exs config/*.exs.example` step, since a worktree's config files are copies of the main checkout's.
   - **Tests:** run with the worktree's partition (`MIX_TEST_PARTITION=_prd<N>`), per app.
4. Confirm `#N` has `code-complete` and its criteria are ticked, then report in 1–3 lines (what changed, commit, anything notable). **Move straight on to the next child**; the user interrupts if they want to.
5. A bug or oversight found mid-PRD → `/jh:prd-create-issue`, then continue (it becomes a child the loop picks up).

When nothing is eligible: all children code-complete → step 4. Otherwise report what remains and why (blocked by #X, HITL) and stop, leaving the worktree for the next run.

### 3. HITL pause

HITL issues need a human (real-world calls, admin consoles, external accounts). For each:

- [ ] Present its acceptance checklist, splitting **what the agent can do** (API calls, queries, posting findings) from **what only the user can do**.
- [ ] Do the agent-side steps when the user is ready, and wait for their confirmation of the rest.
- [ ] When the user says it's done: comment the findings, add `code-complete`, and close it if no commit will (`Closes #N` only rides commits). Amend the PRD and affected sibling issues with anything learned.
- [ ] Resume the loop or the lanes. HITL issues usually unblock siblings.

### 4. Finish: open the PR and clean up

Every item runs in a worktree or through `gh`; the main checkout is only read.

- [ ] **Done:** every child (except `test-plan`) is `code-complete` or closed.
- [ ] **Full suite, once:** `scripts/suite.sh <worktree> <partition> <log-dir>`. For **parallel**, split the apps across the lane worktrees (PARALLEL.md step 5). Fix any failure this PRD caused, in a worktree, then commit and push. A failure that also fails on `main` is pre-existing: note it in the PR rather than fixing it here.
- [ ] **Rebase onto `main`:**
  - If the main checkout's `main` is ahead of `origin/main`, stop and report it; those commits may be another session's unpushed work.
  - Otherwise, in the PRD worktree (or a lane worktree in **parallel**): `git fetch origin && git rebase origin/main`, then push with `--force-with-lease=<prd-branch>:<old head>`.
  - If `main` gained code since the suite ran, re-run the apps whose files both sides changed.
- [ ] **PR:** `gh pr create --base main --head <prd-branch>`, with the title and body `/jh:prd-close` writes: Summary, Child Issues (`Closes #<child> — <title>` each), `Closes #<N>`, and Test Plan with the suite's result. End with the session's PR attribution lines.
- [ ] **Clean up** everything this run created, per [WORKTREES.md](WORKTREES.md) *Cleaning up*: every worktree, its test database (and any other database or table the run created), every `lane/` branch and the local copy of the PRD branch. The PRD branch on GitHub stays; the PR needs it. Leave other sessions' worktrees alone.
- [ ] **Report:**
  - the PR;
  - the suite's result;
  - what was cleaned up;
  - anything left over (pre-existing failures, release to-dos the PRD needs).

  Then offer `/jh:prd-merge <PR>`, and `/jh:release` after it.

Add the PRD's release to-dos (rollback steps, deploy-time steps) to `RELEASE-TODO.md` on `main` before opening the PR, per the global instructions.

## Commentary

Keep issue comments light: `/jh:tdd` already posts the plan, the commit link and the `code-complete` label. Don't add ralph-style "Auto-picked" or "Ralph summary" comments, and never emit `<ralph>DONE</ralph>`.

## Skills it uses

| Skill | How |
|---|---|
| `/jh:tdd` | Per child, the red/green loop, commit, push and `code-complete`; run in a worktree with step 1's overrides |
| `/jh:prd-create-issue` | For bugs found mid-PRD |
| `/jh:prd-close` | **Not called.** Its steps (rebase, PR) run here, in a worktree; its PR body is the template |
| `/jh:prd-merge`, `/jh:release`, `/jh:prd-to-test-plan` | Offered once the PR is open |
| `/jh:prd-tdd`, `/jh:gh-issues-tdd` | **Not called.** Their claim and base rules are reused by reference |

Rerunning `/jh:prd-work <N>` resumes where it left off. State lives in the issue labels, the PRD branch, and any worktree of this PRD still on disk; reuse that worktree rather than creating another. A run that stops before the PR (blocked children, a HITL pause) leaves its worktrees for the next run.
