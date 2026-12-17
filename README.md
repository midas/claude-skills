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

The repo is private, so Claude Code clones it with your own git access: an SSH
key in your agent, or `gh auth login` followed by `gh auth setup-git`.

Updates arrive when `version` in `plugins/jh/.claude-plugin/plugin.json` changes.
Get them with `/plugin marketplace update midas`, or turn on auto-update for the
marketplace under `/plugin` › Marketplaces.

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
- Keep personal details out: names, usernames, account-specific tokens and machine paths.
- Check the plugin before merging: `claude plugin validate plugins/jh`.
