---
name: tdd
description: Test-driven development with red-green-refactor loop. Supports both GitHub issues and local file artifacts. Use when user wants to build features or fix bugs using TDD, mentions "red-green-refactor", wants integration tests, or asks for test-first development.
---

# Test-Driven Development

## Philosophy

**Core principle**: Tests should verify behavior through public interfaces, not implementation details. Code can change entirely; tests shouldn't.

**Good tests** are integration-style: they exercise real code paths through public APIs. They describe _what_ the system does, not _how_ it does it. A good test reads like a specification - "user can checkout with valid cart" tells you exactly what capability exists. These tests survive refactors because they don't care about internal structure.

**Bad tests** are coupled to implementation. They mock internal collaborators, test private methods, or verify through external means (like querying a database directly instead of using the interface). The warning sign: your test breaks when you refactor, but behavior hasn't changed. If you rename an internal function and tests fail, those tests were testing implementation, not behavior.

See [tests.md](tests.md) for examples and [mocking.md](mocking.md) for mocking guidelines.

## Anti-Pattern: Horizontal Slices

**DO NOT write all tests first, then all implementation.** This is "horizontal slicing" - treating RED as "write all tests" and GREEN as "write all code."

This produces **crap tests**:

- Tests written in bulk test _imagined_ behavior, not _actual_ behavior
- You end up testing the _shape_ of things (data structures, function signatures) rather than user-facing behavior
- Tests become insensitive to real changes - they pass when behavior breaks, fail when behavior is fine
- You outrun your headlights, committing to test structure before understanding the implementation

**Correct approach**: Vertical slices via tracer bullets. One test → one implementation → repeat. Each test responds to what you learned from the previous cycle. Because you just wrote the code, you know exactly what behavior matters and how to verify it.

```
WRONG (horizontal):
  RED:   test1, test2, test3, test4, test5
  GREEN: impl1, impl2, impl3, impl4, impl5

RIGHT (vertical):
  RED→GREEN: test1→impl1
  RED→GREEN: test2→impl2
  RED→GREEN: test3→impl3
  ...
```

## Mode Detection

Determine whether the project uses GitHub:

```bash
gh repo view &>/dev/null 2>&1
```

- **GitHub mode**: Command succeeds — use `gh` CLI for issues, branches, and labels.
- **Local mode**: Command fails — read/update artifacts in `docs/prds/` and `docs/issues/`.

## Arguments

**GitHub mode**: A GitHub issue number or URL (optional).

**Local mode**: A local issue file path (optional), e.g. `docs/prds/PRD-1/001-setup-schema.md` or `docs/issues/001-fix-bug.md`.

The **last** argument may be a **mode**: `afk` (or `auto`) or `hitl` (default). When omitted, defaults to `hitl`.

- `hitl` — human-in-the-loop: confirm plans and ask questions as usual.
- `afk` / `auto` — autonomous: skip all confirmations, make decisions independently. In GitHub mode, document decisions as issue comments. In local mode, append decisions to a `## TDD Notes` section at the bottom of the issue file.

Examples: `/tdd 42 afk`, `/tdd docs/prds/PRD-1/001-setup-schema.md`, `/tdd afk`

An optional `--base <ref>` sets the branch the new work branches from (default `main`). The orchestrating `/gh-issues-tdd` skill passes this to **stack** dependent work on an unmerged dependency's branch (see its "Resolve the base branch" step). When `--base` is omitted, everything branches from `main` as before. Throughout the branch setup below, let `BASE` be the `--base` argument, or `main` if not provided.

## Workflow

### 0. Locate the work item and set up branch

#### GitHub mode

Ask the user for a GitHub issue number or URL (skip if already provided as an argument). If provided, fetch it with `gh issue view <number>` to get the acceptance criteria, context, and labels.

**Parent PRD detection**: Check the issue body for a `## Parent PRD` section containing a reference like `#1`. If found, fetch the parent PRD with `gh issue view <parent_number>` for full context.

**Direct PRD detection**: If no `## Parent PRD` section is found, check the issue's labels for the `prd` label. If present, this is a childless PRD being worked directly — the issue itself is both the PRD and the work item. Use the issue's own number as the PRD number for branch naming and commit prefixes.

**`dont-work` guard**: Check for the `dont-work` label on the issue **and** on its parent PRD (if a `## Parent PRD` section was found — `dont-work` on a PRD is inherited by all of its children). If either carries it, the work item is off-limits:

- **`afk` mode** → **abort immediately**. Do not create a branch, write tests, commit, or comment on the issue. Report which issue (or parent) is labelled `dont-work` and stop.
- **`hitl` mode** → stop and tell the user the issue is labelled `dont-work` (naming the parent if the label came from the parent), then ask for explicit confirmation to override. Only continue if they confirm.

**Branch setup — PRD child issue** (parent PRD found) **or direct PRD** (`prd` label, no parent):

Use the parent PRD number if this is a child issue, or the issue's own number if this is a direct PRD.

1. Check if a branch already exists for the PRD:
   - Run `git branch -a | grep feat/prd-<prd_number>/` to find an existing branch
   - If found, check it out and pull latest: `git checkout <branch> && git pull`
2. If no branch exists, check out the base branch and create the PRD branch from it:
   - `git fetch origin && git checkout <BASE> && git pull`
   - Derive a branch name: `feat/prd-<prd_number>/<slug>` where `<slug>` is a kebab-case summary of the PRD title
   - Create it via GitHub so it's linked to the PRD issue: `gh issue develop <prd_number> --name <branch_name> --base <BASE>`
   - Check out the new branch: `git checkout <branch_name>`

**Branch setup — standalone issue** (no parent PRD):

1. Determine the branch prefix from the issue's labels:
   - `bug` label → `fix/`
   - `feature-request` label (or no type label) → `feat/`
2. Check if a branch already exists for the issue:
   - Run `git branch -a | grep '<prefix><issue_number>/'` to find an existing branch
   - If found, check it out and pull latest: `git checkout <branch> && git pull`
3. If no branch exists, check out the base branch and create the issue branch from it:
   - `git fetch origin && git checkout <BASE> && git pull`
   - Derive a branch name: `<prefix><issue_number>/<slug>` where `<slug>` is a kebab-case summary of the issue title
   - Create it via GitHub so it's linked to the issue: `gh issue develop <issue_number> --name <branch_name> --base <BASE>`
   - Check out the new branch: `git checkout <branch_name>`

If no issue is provided, proceed with the user's verbal description and skip branch setup.

#### Local mode

Ask the user for a local issue file path (skip if already provided as an argument). If provided, read the file to get the title, acceptance criteria, and frontmatter.

**Parent PRD detection**: Check the frontmatter for a `parent_prd` field. If present, read the parent PRD file (`docs/prds/PRD-<N>.md`) for full context.

**Direct PRD detection**: If the file is a PRD file itself (located at `docs/prds/PRD-<N>.md` with `labels: [prd]` in frontmatter), this is a childless PRD being worked directly.

**`dont-work` guard**: Check the issue file's `labels` frontmatter **and** the parent PRD file's `labels` frontmatter (when `parent_prd` is set) for `dont-work`. If either carries it, the work item is off-limits — **abort** in `afk` mode (no branch, no tests, no `## TDD Notes` entry), or stop and ask for explicit override confirmation in `hitl` mode.

**Branches are created from `--base` (default `main`).** Before creating any new branch, check out an up-to-date base: `git checkout <BASE> && git pull` (`git fetch origin` first if `BASE` is a remote-only dependency branch).

**Branch setup — PRD child issue or direct PRD:**

Use the parent PRD number from frontmatter, or the PRD's own id if working directly.

1. Check if a branch already exists: `git branch -a | grep feat/prd-<prd_number>/`
   - If found, check it out and pull latest: `git checkout <branch> && git pull`
2. If no branch exists:
   - `git checkout <BASE> && git pull`
   - Derive a branch name: `feat/prd-<prd_number>/<slug>`
   - Create it: `git checkout -b <branch_name>`

**Branch setup — standalone issue** (file in `docs/issues/`):

1. Determine the branch prefix from the issue's `labels` frontmatter:
   - Contains `bug` → `fix/`
   - Otherwise → `feat/`
2. Use the issue's `id` from frontmatter for the branch number.
3. Check if a branch already exists: `git branch -a | grep '<prefix><id>/'`
   - If found, check it out and pull latest.
4. If no branch exists:
   - `git checkout <BASE> && git pull`
   - `git checkout -b <prefix><id>/<slug>`

If no issue is provided, proceed with the user's verbal description and skip branch setup.

### 1. Planning

Before writing any code:

- [ ] Identify opportunities for [deep modules](deep-modules.md) (small interface, deep implementation)
- [ ] Design interfaces for [testability](interface-design.md)
- [ ] List the behaviors to test (not implementation steps)

**`hitl` mode (default):**

- [ ] Confirm with user what interface changes are needed
- [ ] Confirm with user which behaviors to test (prioritize)
- [ ] Get user approval on the plan

Ask: "What should the public interface look like? Which behaviors are most important to test?"

**You can't test everything.** Confirm with the user exactly which behaviors matter most. Focus testing effort on critical paths and complex logic, not every possible edge case.

**`afk` mode:**

Make planning decisions autonomously based on the issue's acceptance criteria and the existing codebase.

*GitHub mode*: Comment the plan on the issue:

```
gh issue comment <N> --body "**Auto-plan** (afk mode):

**Interface changes:** <summary of public interface additions/modifications>

**Behaviors to test:**
1. <behavior 1>
2. <behavior 2>
...

**Design decisions:** <any non-obvious choices made and why>"
```

*Local mode*: Append a `## TDD Notes` section to the bottom of the issue file with the same plan content.

Then proceed immediately — do not wait for approval.

### 2. Tracer Bullet

Write ONE test that confirms ONE thing about the system:

```
RED:   Write test for first behavior → test fails
GREEN: Write minimal code to pass → test passes
```

This is your tracer bullet - proves the path works end-to-end.

### 3. Incremental Loop

For each remaining behavior:

```
RED:   Write next test → fails
GREEN: Minimal code to pass → passes
```

Rules:

- One test at a time
- Only enough code to pass current test
- Don't anticipate future tests
- Keep tests focused on observable behavior

### 4. Refactor

After all tests pass, look for [refactor candidates](refactoring.md):

- [ ] Extract duplication
- [ ] Deepen modules (move complexity behind simple interfaces)
- [ ] Apply SOLID principles where natural
- [ ] Consider what new code reveals about existing code
- [ ] Run tests after each refactor step

**Never refactor while RED.** Get to GREEN first.

### 5. Format, commit, push, and label

After all tests pass and refactoring is complete, run these pre-commit steps in order:

1. `cp config/{dev,test}.exs config/{dev,test}.exs.example` — sync tracked example files with gitignored originals
2. `mix format` — ensure consistent code style
3. `mix compile --force --warnings-as-errors` — fail on any compiler warning

   If this reports warnings, determine whether **your work** caused them before committing:
   - List the files you changed on this branch: `git diff --name-only <BASE>...HEAD` (plus any uncommitted changes via `git status`).
   - For each warning, check whether it is in (or caused by) one of those files. When unsure, blame the line: `git log -1 -L <line>,<line>:<file>`.
   - **Warnings you introduced** — fix them, re-run tests, and only then commit. Never commit code that adds a warning.
   - **Pre-existing warnings** (already on `BASE`, untouched by your work) — leave them; they are out of scope for this issue. Mention them to the user (or note them in the issue comment / `## TDD Notes` in `afk` mode) so they aren't lost.

Then **immediately** commit, push, and mark complete without prompting the user. The branch and git log are the checkpoint for humans — do not ask for confirmation.

Only perform this step when working from an issue (GitHub or local).

#### GitHub mode

1. **Commit** with a message that references the issue. The format depends on the issue type:

   **PRD child issue** (has parent PRD):
   ```
   [FEAT|<parent_prd_number>] <summary of changes>

   <description>

   Closes #<child_issue_number>
   ```
   The prefix uses the parent PRD issue number: `[FEAT|1]`, `[FEAT|2]`, etc.

   **Direct PRD** (`prd` label, no parent — working the PRD itself):
   ```
   [FEAT|<prd_number>] <summary of changes>

   <description>

   Closes #<prd_number>
   ```
   Uses the PRD's own issue number in the prefix and closes the PRD itself.

   **Standalone issue** (no parent PRD):
   ```
   [FIX|<issue_number>] <summary of changes>

   <description>

   Closes #<issue_number>
   ```
   Use `[FIX|<N>]` for bugs, `[FEAT|<N>]` for feature-requests. Derive the prefix from the issue's labels.

   Follow the repo's commit message conventions (check `git log --oneline -5` for style).

2. **Push** to the feature branch: `git push`

3. **Label** the issue as code-complete: `gh issue edit <issue_number> --add-label "code-complete"`
   - If the `code-complete` label doesn't exist, create it first:
     `gh label create "code-complete" --description "Implementation complete, awaiting PR merge" --color 0E8A16`

4. **Comment the commit URL** on the issue for traceability:
   ```
   COMMIT_SHA=$(git rev-parse HEAD)
   REPO_URL=$(gh repo view --json url --jq '.url')
   gh issue comment <issue_number> --body "**Commit:** ${REPO_URL}/commit/${COMMIT_SHA}"
   ```

The `Closes #<number>` in the commit message will auto-close the issue when the feature branch is merged to main via PR.

#### Local mode

1. **Commit** with a message that references the local issue. The format depends on the issue type:

   **PRD child issue** (has `parent_prd` in frontmatter):
   ```
   [FEAT|PRD-<parent_prd>] <summary of changes>

   <description>

   Implements PRD-<parent_prd> issue <id>: <title>
   ```

   **Direct PRD** (file is `docs/prds/PRD-<N>.md`):
   ```
   [FEAT|PRD-<N>] <summary of changes>

   <description>

   Implements PRD-<N>: <title>
   ```

   **Standalone issue** (file in `docs/issues/`):
   ```
   [FIX|<id>] <summary of changes>

   <description>

   Implements issue <id>: <title>
   ```
   Use `[FIX|<N>]` if labels contain `bug`, `[FEAT|<N>]` otherwise.

   Follow the repo's commit message conventions (check `git log --oneline -5` for style).

2. **Push** to the feature branch: `git push` (set upstream if first push: `git push -u origin <branch>`)

3. **Update status** in the local issue file's frontmatter: change `status: open` to `status: code-complete`

## Checklist Per Cycle

```
[ ] Test describes behavior, not implementation
[ ] Test uses public interface only
[ ] Test would survive internal refactor
[ ] Code is minimal for this test
[ ] No speculative features added
```
