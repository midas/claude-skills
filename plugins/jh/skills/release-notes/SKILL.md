---
name: release-notes
description: Writes the release-channel post (Google Chat) for a release reaching staging or prod - plain-language notes for internal staff, in a fixed template, that sum up a release's features, not its commits. Each tag's notes are saved as its GitHub Release once the user approves. A prod post merges the saved notes of every release since prod's current one, word for word, so it matches what staging was told. /jh:release, /jh:promote and /jh:hotfix run it. Use when the user asks for release notes, a release announcement, or what to post in the release channel about staging or prod.
argument-hint: "[X.Y.Z] [staging|prod]"
---

# Release notes

```
/jh:release-notes                  # the tag staging runs, for staging
/jh:release-notes 1.76.0           # that tag, for staging
/jh:release-notes prod             # prod's post for the release on staging, since prod's current one
/jh:release-notes 1.76.0 prod      # prod's post for 1.76.0
```

A tag's notes are written once and saved as its GitHub Release body. Posts are built from them by
`${CLAUDE_PLUGIN_ROOT}/lib/deploy/release-notes.sh` (`$S/release-notes.sh`, run from the project's
root), word for word. If the project's `gh` needs another account, prefix each call with that
account's `GH_TOKEN` (`GH_TOKEN=$(gh auth token --user <that account>)`).

## Workflow

1. **Tag and environment.** `git fetch -q origin --tags`. The environment defaults to `staging`,
   or `prod` when there's no `_staging/docker-compose.yml`. The tag defaults to staging's pin
   (`source $S/lib.sh; pinned_tag staging`), for prod too, or to prod's pin with no staging.
2. **Releases covered.** Staging: just the tag. Prod: `$S/release-notes.sh covers <tag> [<from>]`,
   every release since prod's current one, oldest first. `/jh:promote` passes prod's previous tag
   as `<from>`. If prod doesn't run the tag yet, say the post is for after the promotion. If it
   lists nothing (a rollback), there's no post: say so and stop.
3. **Each release's notes,** from `$S/release-notes.sh get <tag>`:
   - **Exit 0:** they're saved. Never re-draft or polish them. Rewrite them only when the user
     asks, with the approval in step 5 and `put … --replace`.
   - **Exit 3** (none saved): draft them (below) into a scratch file.
   - **Exit 4** (a GitHub Release the script didn't write): show its body and ask whether to
     replace it with a draft.
4. **The post:** `$S/release-notes.sh post <env> <tag> <release>...`, oldest first. Pass
   `X.Y.Z` for saved notes and `X.Y.Z=<file>` for a draft. It prints the header, then every
   release's bullets merged into one set of sections. It leaves out an Improved or Fixed bullet
   about a feature that's New in an earlier release of the same post, and says so on stderr: tell
   the user what it left out. If it says a release's saved notes don't follow the template, show
   why and offer to fix only the layout and labels, keeping every sentence, saved after a yes
   with `put … --replace`.

   Don't edit the post by hand. Show it in a ```` ```text ```` fence, because the terminal renders
   Markdown and would drop the asterisks, and copy it with `pbcopy` when that exists.
5. **Save only after a yes.** For each newly drafted release, ask with AskUserQuestion, header
   `Notes`: `Save these as <tag>'s GitHub Release?` Options: `Save`, `Change something`,
   `Don't save`.
   - **Save:** `$S/release-notes.sh put <tag> <file>` (it checks the template) and give its URL.
   - **Change something:** change the draft, run `post` again, show it and ask again.
   - **Don't save:** still hand over the post. Say the next post for this tag gets a fresh draft
     that may not match this one, and that a prod post can't be built until it's saved.
6. **Put saved notes in the app,** when the project has `bin/upload-release-notes`: run it from the
   project's root after any `put` in steps 3 to 5, once all are saved. The yes to saving covers it.
   Run it for a prod post too, even when every release's notes were already saved, in case an
   earlier upload was missed. Skip it when none of the covered releases has saved notes. If it
   fails, the notes are still saved and the release isn't blocked: report the error, and that the
   app won't show these notes until the script has run.

## Drafting a release's notes

The readers are internal staff (ops, support, billing), reading in Google Chat.

1. `$S/release-notes.sh commits <tag>` lists what the release adds, with commit bodies.
2. Group the commits into features. Commits that share an issue number (`[FEAT|550]`,
   `[FIX|550]`) are one feature. Read that issue or PRD (`gh issue view <n>`) to learn what it
   is in the business's words, and use the glossary (`UBIQUITOUS-LANGUAGE.md`) for terms staff
   know. A fix to a feature that ships in the same release is part of the feature, not a fix.
3. Leave out what staff can't see: tests, docs, refactors, chores, env templates, deploy and CI
   plumbing. If you can't tell whether a change shows, check `git show --stat <sha>`.
4. Fill in the template, like the example below. `$S/release-notes.sh check <file>` must pass.

Rules:
- Always all four sections, *New*, *Improved*, *Fixed* and *Good to know*, in that order with a
  blank line between them. A section with nothing in it is `• None`, alone.
- Each bullet is one line, `• *<Feature>*: <a sentence or two>`. Add `(<who it's for>)` after the
  name when it isn't everyone. A *Fixed* bullet describes the symptom staff saw, not the cause.
  *Good to know* is for something staff must do or will notice: a new setting, a report that
  starts empty.
- Name a feature the same way every time. When a bullet changes a feature an earlier release
  announced, use that release's name for it exactly (`get` its notes), so a prod post that merges
  both can tell it's the same feature.
- Write one bullet per feature per section, however many commits built it.
- Use plain words: no code, file or module names, issue or PRD numbers, SHAs, migrations,
  env vars or job names.
- Word it so it's true on staging and in prod, because both posts use it. Describe only what's
  in the release, and promise nothing that's still coming.
- If staff see no change, every section is `• None` except *Good to know*:
  `• *Behind the scenes*: Nothing changes for you.`
- Google Chat formatting only: `*bold*`, `_italic_` and `•`. No `#` headings, `**`, tables or
  `[text](url)` links.

Example, for shape and tone:

```text
*New*
• *Overdue task reminders*: Anyone with a task past its due date gets one reminder email the next morning.
• *Team Activity report* (admins only): Each team's completed tasks and comments for a month, with a CSV export.

*Improved*
• *Project page*: Projects with long histories open faster.

*Fixed*
• *Time Report*: Entries that end near midnight no longer land on the wrong day.

*Good to know*
• None
```
