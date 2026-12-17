# claude-skills

A Claude Code plugin marketplace (`midas`) holding one plugin, `jh`: the
development skills used across projects. A skill at
`plugins/jh/skills/<name>/SKILL.md` runs as `/jh:<name>`.

## Install

In Claude Code:

```
/plugin marketplace add midas/claude-skills
/plugin install jh@midas
```

Or from a shell: `claude plugin marketplace add midas/claude-skills`, then
`claude plugin install jh@midas`.

The repo is public, so installing needs no GitHub sign-in.

Updates arrive when `version` in `plugins/jh/.claude-plugin/plugin.json` changes.
Get them with `/plugin marketplace update midas`, or turn on auto-update for the
marketplace under `/plugin` › Marketplaces.

## What's in it

- **Releasing and deploying** (projects with `_<env>/docker-compose.yml` pins): `bump`, `release`,
  `promote`, `hotfix`, `versions`, `release-notes`. Their scripts are in `plugins/jh/lib/deploy/`.
- **PRDs and issues:** `write-a-prd`, `grill-me`, `prd-to-issues`, `prd-to-plan`,
  `prd-to-test-plan`, `prd-work`, `prd-tdd`, `prd-close`, `prd-merge`, `prd-create-issue`,
  `gh-create-issue`, `gh-issues-tdd`, `local-issues-tdd`, `gh-pr-create`, `gh-pr-merge`,
  `triage-issue`.
- **Writing code:** `tdd`, `clean-project`, `improve-codebase-architecture`,
  `ubiquitous-language`, `ex-commit`.
- **New Elixir/Phoenix umbrellas:** `ex-scaffold-umbrella`, `ex-scaffold-umbrella-app`,
  `ex-scaffold-auth`, `ex-scaffold-jobs`.
- **Skills themselves:** `write-a-skill`.

## A skill lives in one place

A skill is kept in exactly one place at a time. Two copies drift apart, and both
show up as commands of the same name.

- **Drafts and personal-only skills** live in the dotfiles repo (`claude/.claude/skills/`,
  symlinked to `~/.claude/skills`), under a prefix other than `jh:` (for example `draft:`), so a
  draft never shadows a skill here.
- **Shared skills live here.** Change one on a branch, and try it with
  `claude --plugin-dir plugins/jh`, which loads the plugin from this clone for that session.
  Merging to `main` with a `version` bump is the release.
- **Promoting a draft** copies its folder here as `plugins/jh/skills/<name>/` (dropping the
  prefix). The dotfiles copy is deleted only when the release holding it is published and being
  installed, never before: until then the dotfiles copy is the only working one.

## Writing a skill for the plugin

- Refer to files shipped with the plugin through `${CLAUDE_PLUGIN_ROOT}` (the plugin's root) or
  `${CLAUDE_SKILL_DIR}` (the skill's own folder), never through `~/.claude/skills/...`. Claude Code
  fills these in inside `SKILL.md`; they are not exported to shell commands.
- Check the plugin before merging: `claude plugin validate plugins/jh`.

## Scrub every skill before it lands here

This repo is public. Before a skill is promoted, take out:

- **Infrastructure details:** hostnames, IP addresses, SSH ports and users, server and database
  names, registry paths, and the names of env files that hold secrets. Read them from the project
  at run time instead (for example the port `bin/push-orchestration` sets).
- **Accounts and people:** GitHub and machine usernames, email addresses, and the names of
  clients, providers or staff.
- **Product and business details:** real features of a company's product, issue and PRD numbers,
  prices, fees and accounting ids. Use made-up examples.
- **Anything secret,** which should never have been in a skill: tokens, keys, passwords.

Server provisioning and hardening skills don't come here at all: they stay personal in the
dotfiles. Skills for one project belong in that project's own `.claude/skills/`.
