---
name: write-a-prd
description: Create a PRD through user interview, codebase exploration, and module design, then submit as a GitHub issue or local file. Use when user wants to write a PRD, create a product requirements document, or plan a new feature.
---

This skill will be invoked when the user wants to create a PRD. You may skip steps if you don't consider them necessary.

## Mode Detection

Determine whether the project uses GitHub:

```bash
gh repo view &>/dev/null 2>&1
```

- **GitHub mode**: Command succeeds — use `gh` CLI for issues and labels.
- **Local mode**: Command fails — write artifacts to `docs/prds/`.

## Existing Issue Mode

### GitHub mode

If the user provides a GitHub issue number or URL as an argument:

1. Fetch the issue content with `gh issue view <number>`.
2. Use the issue title and body as seed context — treat it as the user's initial description of the problem and any solutions they've outlined.
3. Proceed through the normal interview and exploration steps below, but you already have a starting point so you can skip step 1 if the issue provides sufficient detail (ask clarifying questions only for gaps).
4. When the PRD is complete, **overwrite** the existing issue instead of creating a new one:
   ```bash
   gh issue edit <number> --title "[PRD-<number>] <title>" --body "$(cat <<'EOF'
   <prd body here>
   EOF
   )"
   ```
   Also ensure the `prd` label is added to the issue (`gh issue edit <number> --add-label prd`).
5. Skip the issue-creation step in step 5 below — you've already updated the issue in place.

### Local mode

If the user provides a local PRD file path (e.g., `docs/prds/PRD-3.md`) as an argument:

1. Read the file to get the existing title and body as seed context.
2. Proceed through the interview steps, skipping step 1 if the file provides sufficient detail.
3. When the PRD is complete, **overwrite** the file in place with updated frontmatter and body.
4. Skip the creation step in step 5 below.

## Standard Mode

1. Ask the user for a long, detailed description of the problem they want to solve and any potential ideas for solutions.

2. Explore the repo to verify their assertions and understand the current state of the codebase.

3. Interview the user relentlessly about every aspect of this plan until you reach a shared understanding. Walk down each branch of the design tree, resolving dependencies between decisions one-by-one.

4. Sketch out the major modules you will need to build or modify to complete the implementation. Actively look for opportunities to extract deep modules that can be tested in isolation.

A deep module (as opposed to a shallow module) is one which encapsulates a lot of functionality in a simple, testable interface which rarely changes.

Check with the user that these modules match their expectations. Check with the user which modules they want tests written for.

Also determine whether this PRD **depends on another open PRD or standalone issue** whose work lives on a separate branch that has not yet merged. If so, capture it in the `## Depends on` section of the template — this stacks the PRD's branch on the dependency's branch before merge (read by `/gh-issues-tdd`). This is distinct from child-issue sequencing *within* one PRD, which uses `## Blocked by` and is handled later by `/prd-to-issues`.

5. Once you have a complete understanding of the problem and solution, use the template below to write the PRD.

### GitHub mode — create the issue

Before creating the issue, check if a `prd` label exists in the repo (`gh label list --search prd`). If it doesn't, create it (`gh label create prd --color 0E8A16 --description "Product Requirements Document"`). Add `--label prd` to the issue.

After the issue is created, update its title to include the `[PRD-<N>]` prefix using the assigned issue number:

```bash
gh issue edit <number> --title "[PRD-<number>] <original title>"
```

This ensures all child issues (created by `/prd-to-issues` or `/prd-create-issue`) share the same `[PRD-<N>]` prefix and can be found together in a single search.

### Local mode — write the file

1. Create the `docs/prds/` directory if it doesn't exist: `mkdir -p docs/prds`
2. Determine the next PRD number by scanning existing files:
   ```bash
   ls docs/prds/PRD-*.md 2>/dev/null | sed 's/.*PRD-\([0-9]*\)\.md/\1/' | sort -n | tail -1
   ```
   If no files exist, start at 1. Otherwise, increment the highest number.
3. Write the PRD to `docs/prds/PRD-<N>.md` with YAML frontmatter:

```markdown
---
id: <N>
title: "<PRD title>"
status: open
labels: [prd]
created: <YYYY-MM-DD>
---

<PRD body using template below>
```

4. Report the file path to the user.

<prd-template>

## Depends on

Include this section **only if** this PRD builds on another open PRD or standalone issue whose work lives on a separate branch that has not yet merged. List each dependency as `- #<number>`; the PRD's branch will be stacked on the dependency's branch during development. The merge PR will still be opened against `main` — the dependency PR is merged to `main` first, then this branch is rebased onto `main` for a clean diff. **Omit this section entirely when there is no such dependency.** Do not use this for child-issue sequencing within a single PRD — that uses `## Blocked by` and is added later by `/prd-to-issues`.

## Problem Statement

The problem that the user is facing, from the user's perspective.

## Solution

The solution to the problem, from the user's perspective.

## User Stories

A LONG, numbered list of user stories. Each user story should be in the format of:

1. As an <actor>, I want a <feature>, so that <benefit>

<user-story-example>
1. As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending
</user-story-example>

This list of user stories should be extremely extensive and cover all aspects of the feature.

## Implementation Decisions

A list of implementation decisions that were made. This can include:

- The modules that will be built/modified
- The interfaces of those modules that will be modified
- Technical clarifications from the developer
- Architectural decisions
- Schema changes
- API contracts
- Specific interactions

Do NOT include specific file paths or code snippets. They may end up being outdated very quickly.

## Testing Decisions

A list of testing decisions that were made. Include:

- A description of what makes a good test (only test external behavior, not implementation details)
- Which modules will be tested
- Prior art for the tests (i.e. similar types of tests in the codebase)

## Out of Scope

A description of the things that are out of scope for this PRD.

## Further Notes

Any further notes about the feature.

</prd-template>
