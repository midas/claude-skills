#!/usr/bin/env bash
# Release notes, kept as each version tag's GitHub Release body, so a post about a release
# always repeats the notes saved for it (/jh:release-notes).
#
# Usage:
#   release-notes.sh commits <tag>        Read-only. The commits <tag> adds over every earlier
#                                         release, oldest first, with their bodies. Leaves out
#                                         merges, "Bump version." and "Deploy X.Y.Z to <env>".
#   release-notes.sh covers <tag> [<from>]
#                                         Read-only. The releases a prod post for <tag>
#                                         announces, oldest first: every version tag in <tag>'s
#                                         history that isn't in <from>'s. <from> defaults to the
#                                         tag prod ran before <tag>, by this branch's pins in
#                                         _prod/docker-compose.yml. Prints nothing for a rollback.
#   release-notes.sh get <tag>            Read-only. Prints <tag>'s saved notes. Exits 3 when
#                                         <tag> has no GitHub Release, and 4 (printing its body)
#                                         when it has one this script didn't write.
#   release-notes.sh check <file>         Read-only. Checks that <file> follows the template
#                                         (below) and prints each line that doesn't.
#   release-notes.sh post <staging|prod> <tag> <release>...
#                                         Read-only. Prints the release-channel post for <tag>:
#                                         the header, then the notes of each <release>, oldest
#                                         first, merged into one set of sections. A <release> is
#                                         X.Y.Z for its saved notes, or X.Y.Z=<file> for a draft.
#                                         Exits 3 when a release has no saved notes.
#   release-notes.sh put <tag> <file> [--replace]
#                                         Saves <file> as <tag>'s notes, creating its GitHub
#                                         Release. Refuses notes that don't follow the template,
#                                         and overwriting a body without --replace.
#
# The template: the four sections below, in this order, separated by a blank line. Each has one
# bullet per line, "• *<Feature>*: <text>" or "• *<Feature>* (<who it's for>): <text>", or
# "• None" alone when it's empty.
#
# A merged post pools every release's bullets under each section, oldest release first, word for
# word. It drops a repeated bullet, and an Improved or Fixed bullet about a feature that's New in
# an earlier release of the same post, since prod never ran the version it changes. The bullets
# match by feature name, ignoring case. "Behind the scenes" is dropped when there's anything else.
#
# gh runs as GH_TOKEN's account when that's set, else as gh's active account.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Marks a GitHub Release body as notes this script saved. GitHub doesn't render it.
MARKER='<!-- jh:release-notes -->'
SECTIONS='*New*|*Improved*|*Fixed*|*Good to know*'
# The notes of a release staff won't notice.
QUIET='• *Behind the scenes*: Nothing changes for you.'

TMPS=()
trap 'rm -f "${TMPS[@]+"${TMPS[@]}"}"' EXIT

require_tag() {
  is_version "${1:-}" || die "Not a version tag: ${1:-<none>}"
  git rev-parse -q --verify "refs/tags/$1" >/dev/null || die "No tag $1 here; run git fetch --tags"
}

# The version tags in a commit's history.
versions_in() { git tag -l --merged "$1" 2>/dev/null | while read -r t; do is_version "$t" && echo "$t"; done; }

commits() {
  require_tag "${1:-}"
  local excludes
  excludes=$(versions_in "$1^" | sed 's/^/^/')
  # shellcheck disable=SC2086 # tag names have no spaces
  git log --no-merges --reverse -E --invert-grep \
    --grep='^Bump version\.$' --grep='^Deploy v?[0-9]+\.[0-9]+\.[0-9]+ to [a-z]+$' \
    --format='=== %h %s%n%b' "$1" $excludes
}

# The tag prod ran before <tag>: prod's pin now, or, when that's already <tag>, the pin
# before the commit that set it.
prev_prod() {
  local c
  if [ "$(pinned_tag prod)" != "$1" ]; then pinned_tag prod; return; fi
  for c in $(git log --format=%H -- _prod/docker-compose.yml); do
    if [ "$(pinned_tag prod "$c^" 2>/dev/null)" != "$1" ]; then
      pinned_tag prod "$c^" 2>/dev/null
      return
    fi
  done
}

covers() {
  require_tag "${1:-}"
  local from=${2:-}
  [ -n "$from" ] || { require_project; from=$(prev_prod "$1"); }
  if [ -z "$from" ]; then
    note "prod has no earlier release; covering every release up to $1" >&2
    versions_in "$1" | sort -V
    return
  fi
  require_tag "$from"
  note "releases since $from" >&2
  git tag -l --merged "$1" --no-merged "$from" | while read -r t; do is_version "$t" && echo "$t"; done | sort -V
}

get() {
  require_tag "${1:-}"
  local body errf
  errf=$(mktemp)
  if ! body=$(gh release view "$1" --json body --jq .body 2>"$errf"); then
    if grep -qi 'release not found' "$errf"; then rm -f "$errf"; exit 3; fi
    die "gh release view $1: $(cat "$errf")"
  fi
  rm -f "$errf"
  body=$(printf '%s\n' "$body" | tr -d '\r')
  if ! grep -qxF "$MARKER" <<<"$body"; then printf '%s\n' "$body"; exit 4; fi
  # The notes without the marker or the blank lines that end them.
  awk -v m="$MARKER" '$0 != m { l[++n] = $0 } END { while (n && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i] }' <<<"$body"
}

# Prints each line of <file> that breaks the template. Fails if there's one.
check() {
  [ -s "${1:-}" ] || die "No notes in ${1:-<none>}"
  awk -v secs="$SECTIONS" '
    function err(m) { printf "  line %d: %s\n", NR, m; bad = 1 }
    function end_section() { if (s && !bullets) err(sec[s] " has no bullets; write \"• None\"") }
    BEGIN { n = split(secs, sec, "|") }
    { sub(/\r$/, "") }
    $0 == "" { blank = 1; next }
    s < n && $0 == sec[s + 1] {
      end_section()
      if (s && !blank) err("no blank line before " $0)
      s++; bullets = 0; none = 0; blank = 0; next
    }
    !s { err("expected " sec[1] " first, found: " $0); blank = 0; next }
    $0 == "• None" || /^• \*[^*]+\*( \([^()]+\))?: [^ ]/ {
      if (none || (bullets && $0 == "• None")) err("\"• None\" must be the only bullet in " sec[s])
      if ($0 == "• None") none = 1
      bullets++; blank = 0; next
    }
    { err("not the next section or a \"• *Feature*: text\" bullet: " $0); blank = 0 }
    END {
      end_section()
      for (i = s + 1; i <= n; i++) { printf "  missing %s\n", sec[i]; bad = 1 }
      exit bad
    }' "$1"
}

# Fails, showing why, unless <file> follows the template. <name> says whose notes they are.
require_template() {
  local problems
  problems=$(check "$1" 2>&1) || { printf '%s\n' "$problems" >&2; die "$2 doesn't follow the template"; }
}

post() {
  local env=${1:-} tag=${2:-} app arg name f status names=() files=() list
  case "$env" in staging | prod) ;; *) die "post: the environment is staging or prod" ;; esac
  require_tag "$tag"
  shift 2
  [ $# -gt 0 ] || die "post: name the releases it covers"
  for arg in "$@"; do
    name=${arg%%=*}
    require_tag "$name"
    f=$(mktemp)
    TMPS+=("$f")
    if [ "$arg" != "$name" ]; then
      [ -s "${arg#*=}" ] || die "No notes in ${arg#*=}"
      cp "${arg#*=}" "$f"
    else
      ( get "$name" ) >"$f" 2>/dev/null
      status=$?
      case "$status" in
        0) ;;
        3) die "$name has no saved notes" 3 ;;
        4) die "$name has a GitHub Release this script didn't write" 4 ;;
        *) die "Couldn't read $name's notes; see: release-notes.sh get $name" ;;
      esac
    fi
    require_template "$f" "$name's notes"
    names+=("$name")
    files+=("$f")
  done

  app=$(sed -n '1s/^# *//p' CLAUDE.md 2>/dev/null | sed 's/ - .*//')
  if [ "$env" = staging ]; then
    printf '*%s %s is on staging for testing*\n' "${app:-$(basename "$PWD")}" "$tag"
  else
    printf '*%s %s is live*\n' "${app:-$(basename "$PWD")}" "$tag"
  fi
  if [ ${#names[@]} -gt 1 ]; then
    list=$(printf '%s, ' "${names[@]:0:${#names[@]}-1}")
    printf '_Includes %s and %s._\n' "${list%, }" "${names[${#names[@]}-1]}"
  fi
  echo
  awk -v secs="$SECTIONS" -v quiet="$QUIET" -v rels="$(IFS='|'; echo "${names[*]}")" '
    BEGIN { n = split(secs, sec, "|"); for (i = 1; i <= n; i++) at[sec[i]] = i; split(rels, rel, "|") }
    FNR == 1 { r++; cur = 0 }
    { sub(/\r$/, "") }
    $0 in at { cur = at[$0]; next }
    $0 == "" || $0 == "• None" { next }
    {
      key = $0; sub(/^• \*/, "", key); sub(/\*.*/, "", key); key = tolower(key)
      if ((cur == 2 || cur == 3) && (key in new_in) && new_in[key] < r) {
        printf "  • left out %s %s bullet; it is New in %s: %s\n", rel[r], sec[cur], rel[new_in[key]], $0 > "/dev/stderr"
        next
      }
      if (cur == 1 && !(key in new_in)) new_in[key] = r
      if ($0 in seen) next
      seen[$0] = 1; total++
      b[cur, ++count[cur]] = $0
    }
    END {
      for (i = 1; i <= n; i++) {
        if (i > 1) print ""
        print sec[i]
        shown = 0
        for (j = 1; j <= count[i]; j++) if (b[i, j] != quiet || total == 1) { print b[i, j]; shown++ }
        if (!shown) print "• None"
      }
    }' "${files[@]}"
}

put() {
  require_tag "${1:-}"
  local tag=$1 file=${2:-} replace=${3:-} status body
  [ -s "$file" ] || die "No notes in ${file:-<none>}"
  require_template "$file" "$file"
  ( get "$tag" ) >/dev/null 2>&1
  status=$?
  case "$status" in
    0) [ "$replace" = --replace ] || die "$tag already has saved notes; overwrite them only with --replace" ;;
    4) [ "$replace" = --replace ] || die "$tag has a GitHub Release this script didn't write; overwrite its body only with --replace" ;;
    3) ;;
    *) die "Couldn't read $tag's GitHub Release; see: release-notes.sh get $tag" ;;
  esac
  git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null || die "$tag isn't on origin; push it first"
  body=$(mktemp)
  TMPS+=("$body")
  { cat "$file"; printf '\n%s\n' "$MARKER"; } >"$body"
  if [ "$status" = 3 ]; then
    gh release create "$tag" --verify-tag --title "$tag" --notes-file "$body" >/dev/null
  else
    gh release edit "$tag" --notes-file "$body" >/dev/null
  fi || die "gh couldn't save $tag's notes"
  ok "Saved $tag's notes: $(gh release view "$tag" --json url --jq .url)"
}

case "${1:-}" in
  commits) commits "${2:-}" ;;
  covers) covers "${2:-}" "${3:-}" ;;
  get) get "${2:-}" ;;
  check) if check "${2:-}"; then ok "${2:-} follows the template"; else die "${2:-} doesn't follow the template"; fi ;;
  post) shift; post "$@" ;;
  put) put "${2:-}" "${3:-}" "${4:-}" ;;
  *) die "Usage: release-notes.sh commits <tag> | covers <tag> [<from>] | get <tag> | check <file> | post <staging|prod> <tag> <release>... | put <tag> <file> [--replace]" ;;
esac
