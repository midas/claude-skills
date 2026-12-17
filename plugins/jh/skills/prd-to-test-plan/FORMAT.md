# Test Plan Format

Use this exact structure when generating test plans.

## Template

```markdown
# Test Plan: [PRD Title]

**Source**: [link to PRD or file path]
**Generated**: [date]
**Roles in scope**: [comma-separated list of roles]

---

## Setup

> Complete these steps before running any test scenarios.

### Prerequisites

- [ ] [Prerequisite 1 — e.g., "Application running locally (`mix phx.server`)"]
- [ ] [Prerequisite 2 — e.g., "Test database seeded (`mix ecto.reset`)"]

### Test Data

Create the following data before testing. Use the admin UI or IEx console as noted.

| Entity | Field Values | How to Create |
|--------|-------------|---------------|
| Organization | Name: "Test Organization" | Admin UI → Organizations → New |
| User   | Email: "admin@test.com", Role: admin | Admin UI → Users → New |

### Test Accounts

| Role | Email | Password | Notes |
|------|-------|----------|-------|
| admin | admin@test.com | password123 | Full access |
| member | member@test.com | password123 | Scoped to own projects |

---

## 1. [Feature Area / Workflow Name]

### 1.1 [Scenario Name]

> [One-line description of what this tests]

**Roles**: `admin`, `member`
**Preconditions**: [Any state required beyond Setup, or "None"]

| Step | Action | Expected Result |
|------|--------|-----------------|
| 1 | Navigate to `/projects` | Project list page loads |
| 2 | Click "New Project" button | Project form modal appears |
| 3 | Fill in Name: "Jane Doe", DOB: "1990-01-15" | Fields accept input |
| 4 | Click "Save" | Modal closes, "Jane Doe" appears in list, success flash shown |

---

### 1.2 [Scenario Name — Edge Case]

> [Description]

**Roles**: `admin`
**Preconditions**: No projects exist in the organization

| Step | Action | Expected Result |
|------|--------|-----------------|
| 1 | Navigate to `/projects` | Empty state message shown: "No projects yet" |

---

## 2. Authorization & Scoping

### 2.1 [Role] cannot [action]

> Verify that [role] is denied access to [resource/action].

**Roles**: `member`
**Preconditions**: Logged in as member

| Step | Action | Expected Result |
|------|--------|-----------------|
| 1 | Navigate directly to `/admin/users` | Redirected to dashboard with "Not authorized" flash |

---

## Summary

| Area | Total Scenarios | Happy Path | Edge Case | Error/Negative | Auth |
|------|----------------|------------|-----------|----------------|------|
| [Area 1] | N | N | N | N | — |
| Authorization | N | — | — | — | N |
| **Total** | **N** | **N** | **N** | **N** | **N** |
```

## Rules

- Every step must have a concrete, verifiable expected result
- Use exact values ("Jane Doe"), not placeholders ("a name")
- Table format for steps — scannable and copy-pasteable
- Number scenarios hierarchically (1.1, 1.2, 2.1) for easy reference
- Keep scenario names short but descriptive
- Include the summary table so stakeholders can see coverage at a glance
- If a scenario requires cleanup after execution, add a "Cleanup" row at the end of the steps table
