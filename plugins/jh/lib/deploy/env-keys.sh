#!/usr/bin/env bash
# Read-only. Checks the env files a deploy of <tag> will leave on <env>'s droplet against the tag's
# templates (_<env>/*.env.example): every key they list must be there. Key names only, never values.
#   - a release or redeploy: the local _<env>/*.env, which deploy.sh pushes with it
#   - a rollback (tag older than what runs): the env files that tag last ran with, which deploy.sh
#     saved in ~/.env-history/<tag>/ on the droplet and restores
# Exits 1 if any key is missing. Usage: env-keys.sh <env> <tag>
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

env="${1:-}" tag="${2:-}"
require_deployable
has_env "$env" && is_version "$tag" || die "Usage: env-keys.sh <env> <X.Y.Z>"
pairs=$(env_files "$env")
[ -n "$pairs" ] || { note "bin/push-orchestration pushes no env files for $env; not checked"; exit 0; }

from=local
running=$(running_tag "$env")
if [ -n "$running" ] && version_lt "$tag" "$running"; then
  if on_env "$env" "test -d ~/.env-history/$tag"; then
    from=history
  else
    note "no saved env files for $tag on the $env droplet (~/.env-history/$tag); a rollback pushes the local _$env/*.env instead"
  fi
fi

keys() { grep -oE '^[A-Za-z_][A-Za-z0-9_]*=' | tr -d = | sort -u; }
missing_any=0
while read -r local remote; do
  example=$(git show "$tag:$local.example" 2>/dev/null) || { note "no $local.example in $tag; $local not checked"; continue; }
  if [ "$from" = history ]; then
    where="~/.env-history/$tag/${remote##*/} on the $env droplet (restored by the rollback)"
    # Only key names leave the droplet, never values.
    have=$(on_env "$env" "grep -oE '^[A-Za-z_][A-Za-z0-9_]*=' ~/.env-history/$tag/${remote##*/} 2>/dev/null" | keys)
  else
    where="$local (pushed with the release)"
    [ -f "$local" ] || { printf '\033[0;31m  ✗ %s\033[0m\n' "$local doesn't exist"; missing_any=1; continue; }
    have=$(keys <"$local")
  fi
  missing=$(comm -23 <(printf '%s\n' "$example" | keys) <(printf '%s\n' "$have") | grep . | tr '\n' ' ' | sed 's/ $//')
  if [ -z "$missing" ]; then
    ok "$where has every key $tag needs"
  else
    printf '\033[0;31m  ✗ %s\033[0m\n' "$where is missing: $missing"
    missing_any=1
  fi
done <<<"$pairs"
exit $missing_any
