# PRD Work — reference

## Finding children

Children carry the parent's prefix in their title:

```
gh issue list --label prd-issue --state all --search "[PRD-<N>] in:title" --limit 100 \
  --json number,title,state,labels,body
```

Keep only titles that start with `[PRD-<N>]` (the search is fuzzy).

## Eligibility

A child is **eligible** when all of these hold:

- state is `OPEN`
- it has neither `code-complete` nor `test-plan` nor `dont-work`
- it is not HITL (see below — HITL children are handled separately, not skipped silently)
- every blocker is satisfied

**Blockers** come from the child's `## Blocked by` section. Every `#<number>` in it is a blocker — plain bullets (`- Blocked by #12`, the format `/jh:prd-to-issues` writes) as well as unchecked checkboxes. A blocker is satisfied when that issue is `code-complete` or closed. A checked box (`- [x] #N`) or "None" means no blocker.

**Order:** lowest issue number first among eligible children. If a HITL child is the lowest *unblocked* incomplete child, pause on it (step 3) before taking later non-HITL children — unless the user has said to work around it, in which case keep going with every child it does not block and stop when only it and its dependants remain.

## HITL detection

A child is HITL when it has the `hitl` label. For older issues without the label, treat it as HITL when its title or body contains `HITL` as a word (e.g. `**HITL.**`, `Type: HITL`). When in doubt, ask the user once.

## Gotchas

- **gh account:** a "could not resolve to a Repository" error means the wrong gh account is active. Prefix commands with `GH_TOKEN=$(gh auth token --user <account>)` rather than `gh auth switch` (another session may depend on the active account).
- **Work in the worktree:** every git, mix and test command for the PRD runs in its worktree (`cd <worktree> && …`); the checkout the session started in is read, never switched. See [WORKTREES.md](WORKTREES.md).
- **Migrations:** fill in a generated migration *before* running any test — otherwise the test database records the empty stub as applied and later runs skip the real one. A worktree's partition needs each new migration applied to it.
- **Full-suite-only failures:** a name test (`FormerNameTest`-style single source of truth checks), list-locking tests, and fixtures that silently drop fields surface only in the full run; budget for one fix commit after it.
- **Clock-dependent tests:** a test that fails identically on the base branch is pre-existing; note it in the issue comment rather than fixing it inside an unrelated child.
