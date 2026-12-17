---
name: prd-to-test-plan
description: Generates a comprehensive manual test plan from a PRD (spec file or GitHub issue). Reads the PRD and its child issues to produce grouped, role-aware test scenarios with setup steps, expected results, and edge cases. Use when the user wants to create a test plan, QA checklist, or manual testing document from a PRD or spec.
---

# PRD to Test Plan

## Inputs

The user provides a PRD source as an argument. If not provided, prompt for it.

Accepted formats:
- **Local file path**: e.g., `readme/specs/015-user-administration.md`
- **GitHub issue URL**: e.g., `https://github.com/org/repo/issues/42`

## Workflow

### 1. Gather context

Read the PRD fully. Then gather child issues for additional context:

- **If GitHub URL**: Use `gh issue view <number>` to read the PRD body. Then find child issues by searching for issues that reference the PRD number in their title (e.g., `gh issue list --search "[PRD-<N>]" --limit 50 --json number,title,body`).
- **If local file**: Read the file. Check the file for any references to GitHub issues. If the current repo has GitHub issues, search for related child issues using the spec name or number.

### 2. Analyze for test scenarios

From the PRD and child issues, extract:

- **User roles** involved and their permission boundaries
- **Happy paths** — core workflows described in the requirements
- **Edge cases** — boundary conditions, empty states, max lengths, concurrent access
- **Error states** — validation failures, unauthorized access, missing data
- **Destructive/negative scenarios** — deactivation, deletion, data loss prevention
- **State transitions** — any FSM or lifecycle flows
- **Cross-cutting concerns** — multi-tenancy scoping, audit trails, notifications

### 3. Generate the test plan

Produce a structured markdown document with the format described in [FORMAT.md](FORMAT.md).

**Grouping rules:**
- Group scenarios by feature area or workflow, not by test type
- Within each group, order: happy path first, then edge cases, then error/negative
- Tag each scenario with the roles it should be tested under
- Include role-specific scenarios in a dedicated "Authorization & Scoping" group

**Coverage rules:**
- Every acceptance criterion from the PRD and child issues must map to at least one test scenario
- Every role mentioned in the PRD gets at least one positive and one negative access test
- Form validations get both valid and invalid input scenarios
- List/index views get empty state, single item, and multi-item scenarios
- Any workflow with more than 2 steps gets a full end-to-end scenario

### 4. Output

Default to creating a **GitHub issue** unless the user explicitly requests a local file or there is no GitHub remote configured.

- **GitHub issue** (default): Create using `gh issue create` with the test plan as the body. Title it `[PRD-<N>] Manual Test Plan` where `<N>` is the PRD number. Apply a `test-plan` label. If the PRD is a GitHub issue, reference it in the body.
- **Local file** (on request only): Write to a path the user specifies, or suggest a default based on the PRD source.

## Important

- Always read child issues — they contain implementation details and acceptance criteria not in the parent PRD.
- Test plans must be **self-contained**: include all setup steps so someone unfamiliar with the codebase can execute them.
- Do not assume seed data exists. Include steps to create any required data, or specify exactly what seed data is needed and how to load it.
- Use concrete, specific values in test steps (e.g., "Enter 'Jane Doe' in the Name field"), not vague instructions (e.g., "Enter a name").
- When a scenario involves multiple roles, write separate sub-scenarios for each role rather than a single scenario with role notes.
