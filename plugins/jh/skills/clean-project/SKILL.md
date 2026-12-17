---
name: clean-project
description: Force-compile the Elixir umbrella project, fix compiler warnings, run all tests, fix failures, and verify root cause via git history. Use when user mentions "clean project", "fix warnings", "fix compiler", "clean build", or wants a full compile-and-test sweep.
---

# Clean Project

Fix all compiler warnings and test failures in a single sweep, verifying root causes against recent git history.

## Workflow

### 1. Force compile with warnings-as-errors

```bash
MIX_ENV=test mix compile --force --warnings-as-errors 2>&1
```

- Capture the full output
- Parse each warning (unused variable, deprecated call, missing spec, etc.)
- Fix warnings **one file at a time**, re-compiling after each fix to confirm resolution
- Repeat until `mix compile --force --warnings-as-errors` exits 0

**Common fixes:**

| Warning | Fix |
|---------|-----|
| unused variable `foo` | Prefix with `_foo` or remove |
| unused alias `Foo` | Remove the alias |
| deprecated function call | Replace with recommended alternative |
| missing `@impl true` | Add annotation if implementing a callback |
| unreachable code | Remove or fix control flow |

Do NOT suppress warnings with `@compile {:no_warn_undefined, ...}` unless the undefined module is genuinely optional.

### 2. Run full test suite

```bash
bin/test 2>&1
```

- Capture the full output
- If all tests pass, skip to step 5
- If tests fail, proceed to step 3

### 3. Investigate failures via git history

Before fixing each failing test, determine **what caused the failure** by checking recent commits:

```bash
# See what changed recently
git log --oneline -10

# Diff the current branch against main for relevant files
git diff main -- <failing_test_file> <likely_source_file>

# Check if the test ever passed on this branch
git log --oneline -- <failing_test_file>
```

For each failure, classify the root cause:

- **Code change broke existing test** — the fix belongs in the source code (or the test needs updating to match intentional behavior change)
- **Test was never updated for new behavior** — update the test to match the new intended behavior
- **Test has a bug** (flaky setup, wrong assertion) — fix the test itself
- **Missing migration or seed data** — run `mix ecto.migrate` or update test setup

Document the root cause as a code comment in the commit message, not in the code.

### 4. Fix and verify

For each failing test:

1. Apply the fix based on root-cause analysis from step 3
2. Run only the failing test to confirm:
   ```bash
   bin/test --apps=<app> test/<path_to_test_file.exs>:<line_number>
   ```
3. Once the individual test passes, run the full app suite to check for regressions:
   ```bash
   bin/test --apps=<app>
   ```

Repeat for all failures.

### 5. Final verification

Run the complete sweep one more time to confirm everything is clean:

```bash
MIX_ENV=test mix compile --force --warnings-as-errors 2>&1 && bin/test 2>&1
```

Both must pass. If new warnings or failures appear, loop back to the relevant step.

### 6. Report

Summarize what was fixed:

```
## Clean Project Report

### Compiler Warnings Fixed
- <file>:<line> — <warning type>: <what was fixed>

### Test Failures Fixed
- <test file>:<line> — <test name>
  Root cause: <classification from step 3>
  Fix: <what was changed>

### Final Status
- Compilation: PASS (0 warnings)
- Tests: PASS (N tests, 0 failures)
```
