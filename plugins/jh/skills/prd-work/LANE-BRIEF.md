# Lane brief template

The orchestrator copies this into the session's scratchpad, fills every `{{…}}`, and points each lane at the copy (PARALLEL.md step 2). Everything below the line is the brief.

---

# PRD-{{N}} lane brief (shared by every lane agent)

You are one of several agents building **PRD-{{N}}: {{PRD title}}** (issue #{{N}}) in parallel. Each agent owns a **lane**: an ordered list of child issues in one area of the code. Read the PRD (`gh issue view {{N}}`) and each child (`gh issue view <child>`) before working it. The PRD's Implementation Decisions are settled; don't reopen them.

## Where you work

- **Your worktree** (named in your prompt) is your only working directory. It is on a local branch `lane/prd-{{N}}-<lane>` that tracks `origin/{{PRD branch}}`.
- Start every command with `cd <your worktree> && …`, or use `git -C <your worktree>`.
- Never touch the main checkout (`{{main checkout path}}`) or another lane's worktree. Never `git checkout`/`switch` another branch, create worktrees, or run a bare `git stash` (the stash is shared by every worktree).
- Gitignored config, `deps` and `_build/test` are already in place. There's no `_build/dev`, so compile and format with `MIX_ENV=test`.

## Commands

- **Tests:** always with your partition, per app, never from the umbrella root: `cd <worktree>/apps/<app> && MIX_TEST_PARTITION=<partition> mix test <files>`. Your partition's database exists and is migrated.
- **A new migration:** generate it in the app with migrations, **fill it in before running any test**, then `MIX_ENV=test MIX_TEST_PARTITION=<partition> mix ecto.migrate` there. After rebasing onto another lane's migration, migrate again.
- **Compile check before every commit,** from the worktree root: `MIX_ENV=test MIX_TEST_PARTITION=<partition> mix compile --force --warnings-as-errors`. Fix warnings you introduced, and note pre-existing ones on the issue.
- **Format only the files you changed,** `MIX_ENV=test mix format <paths>`{{, plus project formatter exceptions}}.
- **Prod and staging are out of bounds:** no prod or staging commands, no deploys, no `RELEASE-TODO.md` edits (the orchestrator keeps that list), no PRs, no merges.

## How to work each issue

Use `/jh:tdd <N> {{mode}}` with these overrides:

- **Skip step 0's branch setup.** You are already on the right branch.
- **Skip the `cp config/*.exs config/*.exs.example` pre-commit step.**
- **Run targeted tests only:** the touched modules' tests, their direct callers', and any test that locks a list you edit (authorization, enums, nav, mail tags). The orchestrator runs the full suite at the end.

Before starting an issue, check that its `## Blocked by` issues are `code-complete` or closed. If they aren't, take the next unblocked issue in your lane. If none is unblocked, **stop and report**; don't wait or poll.

## Committing and pushing (other lanes push to the same branch)

1. Commit only your own paths (`git add <paths>`, never `-A`), with this message:
   ```
   [FEAT|{{N}}] <summary of changes>

   <description>

   Closes #<child>

   {{commit attribution lines}}
   ```
2. `git fetch origin && git rebase origin/{{PRD branch}}`. On a conflict, keep both sides' intent; another lane's work is never dropped. Then re-run your targeted tests and the compile check.
3. `git push origin HEAD:{{PRD branch}}`. If it's rejected, repeat step 2 and push again.
4. On GitHub:
   - `gh issue edit <child> --add-label code-complete`;
   - tick every acceptance criterion you met in the issue body;
   - comment `**Commit:** {{repo URL}}/commit/<sha>`.

## Project rules that bite

{{Project rules: point at AGENTS.md/CLAUDE.md and name the few rules lanes most often miss. For a Phoenix app: match the nearest existing page; UI copy in American Title Case; buttons from the button components module; no hard-coded company name; fixtures that drop fields; known flaky or pre-existing failures to ignore.}}

## Shared code layout (so lanes add files rather than fight over one)

{{Per lane: the modules, pages and functions it owns. Put new logic in new modules; keep edits to large shared files small and well placed.}}

## Reporting

When your lane is done, or you stop because everything left is blocked, report a few lines per issue: the issue, the commit SHA, what changed, and anything notable (deviations from the PRD and why, pre-existing warnings or failures, flaky tests). Don't paste diffs.
