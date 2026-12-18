#!/usr/bin/env bash
# Deploys one release tag to one environment:
#   pin it in _<env>/docker-compose.yml → commit "Deploy <tag> to <env>" → push the branch
#   → save the droplet's env files in ~/.env-history/<running tag>/
#   → push the release script, compose file, env files and maintenance pages (--no-push-nginx)
#   → on a rollback, restore the env files the older tag ran with
#   → ~/bin/release --no-follow on the droplet → wait until the app runs that image without restarting.
# Config ships with the code: the env files go out right before the release, never ahead of it,
# so a restart of the running version can't pick up config meant for the next one.
# Usage: deploy.sh <env> <tag> [--dry-run]
set -u
here=$(dirname "${BASH_SOURCE[0]}")
source "$here/lib.sh"

env="" tag="" dry=false
for a in "$@"; do
  case $a in
    --dry-run) dry=true ;;
    *) if [ -z "$env" ]; then env=$a; else tag=$a; fi ;;
  esac
done
run() { if $dry; then echo "  would run: $*"; else "$@"; fi; }

require_deployable
has_env "$env" || die "Usage: deploy.sh <env> <X.Y.Z> [--dry-run]; there's no _$env/docker-compose.yml"
is_version "$tag" || die "Usage: deploy.sh <env> <X.Y.Z> [--dry-run]"
git diff --cached --quiet || die "Something is already staged; commit or unstage it first"
git diff --quiet -- "_$env/docker-compose.yml" || die "_$env/docker-compose.yml has uncommitted changes; commit or discard them first"

say "Deploying $tag to $env"
image_exists "$tag" || die "$(app_image prod):$tag isn't in the registry; wait for CI (wait-image.sh $tag)"
ok "image $(app_image prod):$tag exists"
host=$(env_host "$env")
ok "$env droplet: $host"
running=$(running_tag "$env")
rollback=false
[ -n "$running" ] && version_lt "$tag" "$running" && rollback=true
remotes=$(env_files "$env" | awk '{print $2}' | tr '\n' ' ')   # e.g. "~/.app.env ~/.release-tasks.env"

old=$(pinned_tag "$env")
if [ "$old" = "$tag" ]; then
  note "_$env/docker-compose.yml already pins $tag; redeploying it"
else
  say "Pinning $tag in _$env/docker-compose.yml (was $old)"
  run perl -pi -e "s#(registry\.digitalocean\.com/[^\":\s]+):\Q$old\E#\$1:$tag#g" "_$env/docker-compose.yml"
  # The subject must stay "Deploy X.Y.Z to <env>" (jh:bump, preflight and versions match it);
  # the body records what to roll back to, and whether the migrations allow it. "Previous" is
  # what the droplet runs, since this branch's pin can lag (a release branch cut from a tag).
  prev=${running:-$old}
  if version_lt "$tag" "$prev"; then
    body="Was $prev (this is a rollback). To undo it: /jh:promote $prev"
  else
    mig=$("$here/migrations.sh" "$prev" "$tag" 2>/dev/null)
    body="Was $prev."
    [ "$env" = prod ] && ! grep -q '^breaks' <<<"$mig" && body+=" Roll back with: /jh:promote $prev rollback"
    if [ -z "$mig" ]; then
      body+=$'\n\n'"No migrations since $prev."
    else
      body+=$'\n\n'"Migrations since $prev (a rollback doesn't undo them):"$'\n'
      body+=$(printf '%s\n' "$mig" | awk -F'\t' '{printf "  %-7s %s%s\n", $1, $2, ($3 != "" ? "  (" $3 ")" : "")}')
      if grep -q '^breaks' <<<"$mig"; then
        body+=$'\n\n'"Rolling back to $prev won't work: it can't run against the migrations marked breaks."
      elif grep -q '^check' <<<"$mig"; then
        body+=$'\n\n'"Read the migrations marked check before rolling back to $prev."
      fi
    fi
  fi
  run git add "_$env/docker-compose.yml"
  run git commit -q -m "Deploy $tag to $env" -m "$body"
  run git push -q -u origin HEAD
fi

if [ -n "${remotes// /}" ]; then
  if [ -n "$running" ]; then
    say "Saving the env files $running runs with in ~/.env-history/$running"
    run on_env "$env" "mkdir -p ~/.env-history/$running && chmod 700 ~/.env-history ~/.env-history/$running && cp -p $remotes ~/.env-history/$running/"
  else
    note "no app running on $env, so there are no env files to save"
  fi
fi

say "Pushing the release script, compose file, env files and maintenance pages"
run orchestrate "$env" --no-push-nginx

if $rollback && [ -n "${remotes// /}" ]; then
  if on_env "$env" "test -d ~/.env-history/$tag"; then
    restore=""
    for r in $remotes; do restore+="cp -p ~/.env-history/$tag/${r##*/} $r && "; done
    say "Rolling back: restoring the env files $tag ran with, from ~/.env-history/$tag"
    run on_env "$env" "${restore}true"
  else
    note "no saved env files for $tag (~/.env-history/$tag); it gets the local _$env/*.env"
  fi
fi

say "Releasing on $host"
if $dry; then
  echo "  would run: on_env $env ~/bin/release --no-follow"
  say "Dry run: nothing was changed"
  exit 0
fi

# The release's output is shown as it runs and kept, because a project's release script may
# carry on past a failed step and still exit 0 (release_failed in lib.sh).
release_log=$(mktemp)
on_env "$env" '~/bin/release --no-follow' 2>&1 | tee "$release_log"
release_status=${PIPESTATUS[0]}
if failures=$(release_failed "$release_status" "$release_log"); then
  [ -n "$failures" ] && printf '\033[0;31m%s\033[0m\n' "$failures" >&2
  die "the release on $host failed (exit $release_status). $env's compose file already pins $tag, and the app may be running it with a migration or seed not applied. Read the error above, fix forward with a new release, and don't report this deploy as done. The full output is in $release_log"
fi
rm -f "$release_log"

say "Waiting for the app to run $tag"
for _ in $(seq 1 18); do
  state=$(on_env "$env" 'cd ~ && c=$(docker compose ps -q app) && docker inspect -f "{{.State.Status}} {{.RestartCount}} {{.Config.Image}}" "$c"' 2>/dev/null)
  case "$state" in
    "running 0 "*":$tag") ok "app running $tag, no restarts"; exit 0 ;;
    *" "[1-9]*) die "the app is restarting ($state); check: ssh $host 'cd ~ && docker compose logs --tail 100 app'" ;;
  esac
  sleep 5
done
die "the app isn't running $tag after 90s ($state)"
