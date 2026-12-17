---
name: triage-issue
description: Triage a bug or issue by exploring the codebase to find root cause, then create a GitHub issue with a TDD-based fix plan. Use when user reports a bug, wants to file an issue, mentions "triage", or wants to investigate and plan a fix for a problem. Accepts an optional GitHub issue number or URL to pull context from and write findings back to.
---

# Triage Issue

Investigate a reported problem, find its root cause, and create a GitHub issue with a TDD fix plan. This is a mostly hands-off workflow - minimize questions to the user.

## Input modes

This skill operates in one of two modes depending on the arguments provided:

- **New issue mode** (no GitHub issue argument): Investigate the problem and create a new GitHub issue with findings.
- **Existing issue mode** (GitHub issue number or URL provided): Fetch the issue for context, investigate the problem, and write the triage findings back as a comment on that issue.

## Process

### 1. Capture the problem

**Existing issue mode**: If a GitHub issue number or URL was provided as an argument, fetch it with `gh issue view <number>`. Extract the problem description, reproduction steps, and any other context from the issue body. Also fetch comments with `gh issue view <number> --comments` for additional context. Proceed directly to step 2 — do not ask the user anything.

**New issue mode**: Get a brief description of the issue from the user. If they haven't provided one, ask ONE question: "What's the problem you're seeing?"

Do NOT ask follow-up questions in either mode. Start investigating immediately.

### 2. Explore and diagnose

Use the Agent tool with subagent_type=Explore to deeply investigate the codebase. Your goal is to find:

- **Where** the bug manifests (entry points, UI, API responses)
- **What** code path is involved (trace the flow)
- **Why** it fails (the root cause, not just the symptom)
- **What** related code exists (similar patterns, tests, adjacent modules)

Look at:
- Related source files and their dependencies
- Existing tests (what's tested, what's missing)
- Recent changes to affected files (`git log` on relevant files)
- Error handling in the code path
- Similar patterns elsewhere in the codebase that work correctly

### 3. Identify the fix approach

Based on your investigation, determine:

- The minimal change needed to fix the root cause
- Which modules/interfaces are affected
- What behaviors need to be verified via tests
- Whether this is a regression, missing feature, or design flaw
- Whether the fix **depends on another open issue or PRD** whose work is on a separate, unmerged branch — if so, record it in the `## Depends on` section (new issue mode only). Infer this from your investigation; do not ask the user, and omit it when there is no such dependency.

### 4. Design TDD fix plan

Create a concrete, ordered list of RED-GREEN cycles. Each cycle is one vertical slice:

- **RED**: Describe a specific test that captures the broken/missing behavior
- **GREEN**: Describe the minimal code change to make that test pass

Rules:
- Tests verify behavior through public interfaces, not implementation details
- One test at a time, vertical slices (NOT all tests first, then all code)
- Each test should survive internal refactors
- Include a final refactor step if needed
- **Durability**: Only suggest fixes that would survive radical codebase changes. Describe behaviors and contracts, not internal structure. Tests assert on observable outcomes (API responses, UI state, user-visible effects), not internal state. A good suggestion reads like a spec; a bad one reads like a diff.

### 5. Output findings

**Existing issue mode**: Post the triage findings as a comment on the existing GitHub issue using `gh issue comment <number>`. Use the comment template below. Then add the `triaged` label to the issue (`gh issue edit <number> --add-label "triaged"` — create the label first if it doesn't exist). Print the issue URL and a one-line summary of the root cause.

**New issue mode**: Create a new GitHub issue using `gh issue create` with the issue template below. Do NOT ask the user to review before creating — just create it and share the URL. Print the issue URL and a one-line summary of the root cause.

<comment-template>

## Triage

### Root Cause Analysis

Describe what you found during investigation:
- The code path involved
- Why the current code fails
- Any contributing factors

Do NOT include specific file paths, line numbers, or implementation details that couple to current code layout. Describe modules, behaviors, and contracts instead. The comment should remain useful even after major refactors.

### TDD Fix Plan

A numbered list of RED-GREEN cycles:

1. **RED**: Write a test that [describes expected behavior]
   **GREEN**: [Minimal change to make it pass]

2. **RED**: Write a test that [describes next behavior]
   **GREEN**: [Minimal change to make it pass]

...

**REFACTOR**: [Any cleanup needed after all tests pass]

### Acceptance Criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] All new tests pass
- [ ] Existing tests still pass

</comment-template>

<issue-template>

## Problem

A clear description of the bug or issue, including:
- What happens (actual behavior)
- What should happen (expected behavior)
- How to reproduce (if applicable)

## Depends on

Include this section **only if** the fix builds on another open issue or PRD whose work is on a separate, unmerged branch — list each as `- #<number>` to stack this branch on it. **Omit this section entirely when there is no such dependency.** (Not for PRD child-issue ordering — that uses `## Blocked by`.)

## Root Cause Analysis

Describe what you found during investigation:
- The code path involved
- Why the current code fails
- Any contributing factors

Do NOT include specific file paths, line numbers, or implementation details that couple to current code layout. Describe modules, behaviors, and contracts instead. The issue should remain useful even after major refactors.

## TDD Fix Plan

A numbered list of RED-GREEN cycles:

1. **RED**: Write a test that [describes expected behavior]
   **GREEN**: [Minimal change to make it pass]

2. **RED**: Write a test that [describes next behavior]
   **GREEN**: [Minimal change to make it pass]

...

**REFACTOR**: [Any cleanup needed after all tests pass]

## Acceptance Criteria

- [ ] Criterion 1
- [ ] Criterion 2
- [ ] All new tests pass
- [ ] Existing tests still pass

</issue-template>
