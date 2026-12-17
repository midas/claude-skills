---
name: ex-commit
description: Create a git commit following Elixir/Phoenix umbrella conventions
disable-model-invocation: true
argument-hint: "[optional: specific files or context]"
---

# Git Commit Procedure

## Pre-Commit

1. Run `mix format`
2. Resolve any compiler warnings introduced by your changes
3. Sync config example files (do this without asking): `cp config/dev.exs config/dev.exs.example && cp config/test.exs config/test.exs.example`

## Run Tests

4. Run `mix test`. If any tests fail, stop and fix them before proceeding. Do not commit with failing tests.

## Gather Context

Run these in parallel:
- `git status` (never use `-uall`)
- `git diff` (staged + unstaged)
- `git log --oneline -5` (for commit message style)

## Draft Commit Message

- Prefix with a tag: `[FEAT]`, `[FIX]`, `[CHORE]`, `[TEST]`, `[DOCS]`, `[REFACTOR]`
- Summarize the nature of the change (add = new feature, update = enhancement, fix = bug fix)
- Focus on *why*, not *what* — keep to 1-2 sentences
- Do not commit files that likely contain secrets (`.env`, credentials). Warn if requested.

## Stage and Commit

- Stage files by name (avoid `git add -A` or `git add .`)
- Use a HEREDOC for the commit message:

```
git commit -m "$(cat <<'EOF'
[TAG] Commit message here.

Co-Authored-By: Claude Opus 4.6 <noreply@anthropic.com>
EOF
)"
```

- Run `git status` after commit to verify success

## Version Bump Commits

The root `mix.exs` version is the **canonical application version** — it is displayed in the production footer. It must always match the current release version.

App-level versions (`web_app`, `domain`, etc.) are bumped independently based on their own changes and may be lower than the canonical version — that is expected and fine. However, no app-level version should ever exceed the canonical root version.

When the commit is a version bump:
- Commit message is always just: `Bump version.` — no version number, no Co-Authored-By
- Always bump the root `mix.exs` version — this is the canonical version shown in prod
- Update the image tag in `_prod/docker-compose.yml` to match the new version
- Only bump app-level `mix.exs` files for apps that actually changed (their versions do not need to match the root)
- After the commit succeeds, create a git tag matching the new version (e.g., `git tag 0.3.0`)
- Do NOT push the tag — the user will push when ready

### Determining the version number

Use semantic versioning. Look at ALL commits since the last tagged bump commit (`git log <last-tag>..HEAD --oneline`) and determine the highest-priority change:

- **Major** (X.0.0): Breaking changes (rare — usually called out explicitly)
- **Minor** (0.X.0): Any `[FEAT]` commit (new functionality)
- **Patch** (0.0.X): `[FIX]`, `[CHORE]`, `[TEST]`, `[DOCS]`, `[REFACTOR]` only

The highest-priority tag wins. For example, if there are 3 `[FIX]` commits and 1 `[FEAT]`, bump minor.

## Rules

- Never amend unless explicitly asked
- Never push unless explicitly asked
- Never use `-i` (interactive) flags
- Never use `--no-verify` or `--no-gpg-sign`
- Never force push to main/master
- If a pre-commit hook fails: fix the issue, re-stage, create a NEW commit (never amend after hook failure — it would modify the previous commit)
- Do not push to the remote unless explicitly asked
