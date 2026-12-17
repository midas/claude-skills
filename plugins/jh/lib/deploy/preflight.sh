#!/usr/bin/env bash
# Read-only checks before promoting a tag to prod. Exits 1 if the promotion must not go ahead.
# Usage: preflight.sh <tag> [rollback]
#
#   1. the promotion rule: a release from main must have run on staging (when there is one),
#      i.e. _staging/docker-compose.yml once pinned it;
#      a patch on prod's line may skip it; an older tag needs "rollback"
#   2. the tag's image is in the registry
#   3. prod's env files (on the droplet) have every key the tag's _prod/*.env.example lists
#   4. the commits and migrations between prod's tag and the target, for the summary
# Prod's current tag is the one its droplet runs (this branch's pin can lag, e.g. on a release
# branch cut from prod's tag). Unless it's a rollback, the target must contain that tag, so a
# promotion never drops a hotfix that hasn't been merged back into main yet.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

tag="${1:-}" rollback=false
[ "${2:-}" = "rollback" ] && rollback=true
require_deployable
is_version "$tag" || die "Usage: preflight.sh <X.Y.Z> [rollback]"
git fetch -q origin --tags 2>/dev/null
git rev-parse -q --verify "refs/tags/$tag" >/dev/null || die "There's no tag $tag"

blocked=0
block() { printf '\033[0;31m  ✗ %s\033[0m\n' "$1"; blocked=1; }

say "What prod runs"
pinned=$(pinned_tag prod)
prod=$(running_tag prod)
if [ -n "$prod" ]; then
  ok "prod's droplet runs $prod"
  [ "$prod" != "$pinned" ] && note "this branch's _prod/docker-compose.yml pins $pinned; the deploy commit sets it to $tag"
else
  prod=$pinned
  note "prod's app isn't running; going by this branch's pin, $pinned"
fi

say "Promotion rule ($prod → $tag)"
if [ "$tag" = "$prod" ]; then
  note "prod already runs $tag; this redeploys it"
elif version_lt "$tag" "$prod"; then
  $rollback && ok "rollback from $prod to $tag (asked for)" ||
    block "$tag is older than prod's $prod; promote it only as a rollback: /jh:promote $tag rollback"
elif ! git merge-base --is-ancestor "$prod" "$tag" 2>/dev/null; then
  block "$tag doesn't contain prod's $prod (a hotfix not merged into main yet?); merge release/${prod%.*} into main and release again"
elif [ "${tag%.*}" = "${prod%.*}" ]; then
  if ran_on_staging "$tag"; then
    ok "patch on prod's line ${prod%.*}.x; it ran on staging"
  else
    ok "patch on prod's line ${prod%.*}.x (a hotfix); it hasn't run on staging"
  fi
elif has_env staging; then
  ran_on_staging "$tag" &&
    ok "$tag ran on staging (_staging/docker-compose.yml pinned it)" ||
    block "$tag hasn't run on staging (_staging/docker-compose.yml never pinned it); release it to staging first"
else
  note "no staging environment in this project; nothing to check"
fi

say "Image"
image_exists "$tag" && ok "$(app_image prod):$tag is in the registry" ||
  block "$(app_image prod):$tag isn't in the registry; wait for CI"

say "The env files prod will run with (key names only)"
"$(dirname "${BASH_SOURCE[0]}")/env-keys.sh" prod "$tag" || blocked=1

say "What changes ($prod → $tag)"
if version_lt "$tag" "$prod"; then from=$tag to=$prod label="newer than $tag (rolled back)"; else from=$prod to=$tag label="new in $tag"; fi
range="$from..$to"
commits=$(git log --no-merges --format='      %h %s' "$range" 2>/dev/null | grep -v -E ' (Bump version\.|Deploy [0-9.]+ to [a-z]+)$')
note "$(printf '%s' "$commits" | grep -c .) commits $label (bumps and deploys left out):"
[ -n "$commits" ] && printf '%s\n' "$commits" | head -25
say "Migrations and rollback ($from → $to)"
migrations=$("$(dirname "${BASH_SOURCE[0]}")/migrations.sh" "$from" "$to" 2>/dev/null)
if [ -z "$migrations" ]; then
  ok "no migrations $label; rolling back to $from stays possible"
else
  breaks=$(printf '%s\n' "$migrations" | grep -c '^breaks')
  checks=$(printf '%s\n' "$migrations" | grep -c '^check')
  note "$(printf '%s\n' "$migrations" | grep -c .) migration(s) $label: $breaks break a rollback to $from, $checks to check by hand"
  printf '%s\n' "$migrations" | awk -F'\t' '{printf "      %-7s %s%s\n", $1, $2, ($3 != "" ? "  (" $3 ")" : "")}'
  if version_lt "$tag" "$prod"; then
    [ "$breaks" -gt 0 ] && block "$tag can't run against the migrations marked breaks, so rolling back to it would fail; fix forward with a new release instead"
    [ "$checks" -gt 0 ] && note "read the migrations marked check before rolling back"
  else
    [ "$breaks" -gt 0 ] && note "once $tag is on prod, rolling back to $prod won't work"
    [ "$checks" -gt 0 ] && note "rolling back to $prod may not work: read the migrations marked check"
    [ "$breaks" -eq 0 ] && [ "$checks" -eq 0 ] && ok "all additive; rolling back to $prod stays possible"
  fi
fi

echo ""
[ "$blocked" -eq 0 ] && ok "preflight passed" || die "preflight failed; don't promote $tag" 1
