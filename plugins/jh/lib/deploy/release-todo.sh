#!/usr/bin/env bash
# Read-only. Lists the open items in the project's release to-do list, RELEASE-TODO.md as it
# stands on main, and says which are due. Prints nothing when the project has no such file.
#
# Usage: release-todo.sh [--at release|promote|hotfix-close] [--prod <tag>]
#   --at    the skill that's running; items with "at <that skill>" are due now
#   --prod  judge "prod has" against this tag, e.g. the one about to be promoted, instead of
#           the tag prod's droplet runs
#
# Each item is a "### Title" under "## Open", with a "- **When:** ..." line of clauses joined
# by " and ". It's due when every clause holds:
#   now                              always
#   at release|promote|hotfix close  while that skill runs
#   prod has <path>                  the tag prod runs contains <path> (a file or directory)
#   on or after YYYY-MM-DD           today is that date or later
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

file=RELEASE-TODO.md
at="" prod=""
while [ $# -gt 0 ]; do
  case "$1" in
    --at) at=$(printf '%s' "${2:-}" | tr '-' ' '); shift 2 ;;
    --prod) prod=${2:-}; shift 2 ;;
    *) die "Unknown argument: $1. Usage: release-todo.sh [--at release|promote|hotfix-close] [--prod <tag>]" ;;
  esac
done

# The list lives on main. On main, read the working tree so unpushed edits count; on any other
# branch (a release/X.Y hotfix), read origin/main's copy.
main=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)
if [ "$(git rev-parse --abbrev-ref HEAD)" = "${main#origin/}" ]; then
  [ -f "$file" ] || exit 0
  content=$(cat "$file")
  where="$file"
else
  git fetch -q origin 2>/dev/null
  content=$(git show "$main:$file" 2>/dev/null) || exit 0
  where="$file on ${main#origin/}"
fi

# One "title<TAB>when" line per open item.
items=$(printf '%s\n' "$content" | awk '
  /^## / { if (t != "") print t "\t" w; t = ""; open = ($0 ~ /^## Open/); next }
  open && /^### / { if (t != "") print t "\t" w; t = substr($0, 5); w = ""; next }
  open && t != "" && /^- .*When:/ {
    line = $0; sub(/.*When:[*]*[[:space:]]*/, "", line); gsub(/`/, "", line)
    sub(/[[:space:]]+$/, "", line); w = line; next
  }
  END { if (t != "") print t "\t" w }')
[ -n "$items" ] || { say "Release to-dos ($where): none open"; exit 0; }

if [ -z "$prod" ] && printf '%s\n' "$items" | grep -q 'prod has '; then
  git fetch -q origin --tags 2>/dev/null
  prod=$( (running_tag prod) 2>/dev/null)
fi

today=$(date +%F)
due_lines="" later_lines="" due=0 later=0
while IFS=$'\t' read -r title when; do
  [ -n "$title" ] || continue
  waiting=""
  [ -n "$when" ] || waiting="a When: line"
  while IFS= read -r clause; do
    clause=$(printf '%s' "$clause" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    [ -n "$clause" ] || continue
    case "$clause" in
      now) ;;
      "at "*)
        [ "${clause#at }" = "$at" ] || waiting+="${waiting:+; }$clause" ;;
      "on or after "*)
        [[ "$today" < "${clause#on or after }" ]] && waiting+="${waiting:+; }$clause" ;;
      "prod has "*)
        if [ -z "$prod" ]; then
          waiting+="${waiting:+; }$clause (couldn't read prod's tag)"
        elif ! git cat-file -e "$prod:${clause#prod has }" 2>/dev/null; then
          waiting+="${waiting:+; }$clause (prod: $prod)"
        fi ;;
      *) waiting+="${waiting:+; }$clause (not a clause this script knows; check it by hand)" ;;
    esac
  done <<EOF
$(printf '%s\n' "$when" | awk '{ gsub(/ and /, "\n"); print }')
EOF
  if [ -z "$waiting" ]; then
    due=$((due + 1)); due_lines+="  ! $title"$'\n'
  else
    later=$((later + 1)); later_lines+="  · $title"$'\n'"      waits for: $waiting"$'\n'
  fi
done <<EOF
$items
EOF

say "Release to-dos ($where): $due due, $later later${prod:+ (prod: $prod)}"
[ -n "$due_lines" ] && printf '\033[0;33m%s\033[0m' "$due_lines"
[ -n "$later_lines" ] && printf '%s' "$later_lines"
exit 0
