#!/usr/bin/env bash
# Read-only. Shows the release each environment's droplet runs and its compose file pins, then
# main's newest release tag and where it has run. Over SSH it only runs `docker ps`. A droplet
# it can't read shows "?". Usage: versions.sh
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ -f _prod/docker-compose.yml ] || die "Run this from a project's root: it needs _prod/docker-compose.yml"
git fetch -q origin --tags 2>/dev/null

branch=$(git rev-parse --abbrev-ref HEAD)
main=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)
git rev-parse -q --verify "$main" >/dev/null || main=${main#origin/}

# prod first, then the other environments.
envs=$(ls -d _*/docker-compose.yml 2>/dev/null | sed 's#^_\(.*\)/docker-compose.yml$#\1#' |
  awk '{print ($0 == "prod" ? 0 : 1), $0}' | sort | cut -d' ' -f2)

printf '%-9s %-9s %s\n' "" "running" "pinned ($branch)"
running_lines=""
running_of() { printf '%s' "$running_lines" | awk -v e="$1" '$1 == e {print $2}'; }
for env in $envs; do
  pinned=$(pinned_tag "$env"); pinned=${pinned:-?}
  repo=$(app_image "$env")
  host=$( (env_host "$env") 2>/dev/null)
  running="" flag=""
  if [ -z "$host" ]; then
    flag="  bin/push-orchestration doesn't name the $env droplet"
  elif ! images=$(on_env "$env" "docker ps --format '{{.Image}}'" 2>/dev/null); then
    port=$(ssh_port)
    flag="  couldn't SSH to $host${port:+ on port $port}"
  else
    running=$(printf '%s\n' "$images" | grep -m1 "^$repo:" | sed 's/.*://')
    [ -z "$running" ] && flag="  no container from $repo is running"
  fi
  running_lines+="$env $running"$'\n'
  [ -n "$running" ] && [ "$running" != "$pinned" ] && flag="  runs something other than this branch's pin"
  printf '%-9s %-9s %-9s%s\n' "$env" "${running:-?}" "$pinned" "$flag"
done
prod_running=$(running_of prod)

newest=$(git tag -l --merged "$main" --sort=-v:refname | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$' | head -1)
if [ -z "$newest" ]; then
  echo "${main#origin/}: no release tags yet"
  exit 0
fi
where=()
for env in $envs; do
  [ "$(running_of "$env")" = "$newest" ] && where+=("on $env")
done
[ "${#where[@]}" -eq 0 ] && has_env staging && ran_on_staging "$newest" && where+=("ran on staging earlier")
if [ "${#where[@]}" -eq 0 ]; then
  printf '%s' "$running_lines" | awk 'NF < 2' | grep -q . && where+=("not seen running (some droplets couldn't be read)") ||
    where+=("not running anywhere")
fi
unreleased=$(git log --no-merges --format=%s "$newest..$main" | grep -cvE '^(Bump version\.|Deploy v?[0-9.]+ to [a-z]+)$')
printf '%s newest tag %s: %s; %s commit(s) since\n' "${main#origin/}" "$newest" "$(IFS=,; echo "${where[*]}" | sed 's/,/, /g')" "$unreleased"

# A hotfix promoted from release/X.Y that main doesn't have yet.
if [ -n "$prod_running" ] && git rev-parse -q --verify "refs/tags/$prod_running" >/dev/null &&
    ! git merge-base --is-ancestor "$prod_running" "$main"; then
  echo "note: prod's $prod_running isn't in ${main#origin/} yet; merge release/${prod_running%.*} into it"
fi
