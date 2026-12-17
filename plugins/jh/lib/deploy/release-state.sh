#!/usr/bin/env bash
# Read-only. Works out where a release of the current branch stands, so /jh:release can resume
# after an interruption or a manual /jh:bump. Prints its reasoning, then one last line:
#   bump               commits since the newest version tag: bump first
#   push <tag>         the newest tag is the release but isn't on origin, or the branch is unpushed
#   build <tag>        pushed, but CI hasn't built the tag's image yet
#   deploy <tag>       built, but staging doesn't run it
#   check <tag>        staging runs it: only validate
#   promote <tag>      built, and the project has no staging: hand it to /jh:promote
# "Since the tag" ignores "Deploy X.Y.Z to <env>" commits, which pin environments, not code.
# Usage: release-state.sh
set -u
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_project
git fetch -q origin --tags 2>/dev/null

tag=$(git tag -l --merged HEAD --sort=-v:refname | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$' | head -1)
if [ -z "$tag" ]; then
  note "no version tag yet"
  echo "bump"; exit 0
fi

since=$(git log --no-merges --format=%s "$tag..HEAD" | grep -cvE '^Deploy v?[0-9.]+ to [a-z]+$')
if [ "$since" -gt 0 ]; then
  note "$since commit(s) since $tag"
  echo "bump"; exit 0
fi
ok "$tag is the release: nothing but deploy commits after it"

branch=$(git rev-parse --abbrev-ref HEAD)
ahead=$(git rev-list --count "origin/$branch..HEAD" 2>/dev/null || echo 1)
if ! git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
  note "$tag isn't on origin yet"
  echo "push $tag"; exit 0
fi
if [ "$ahead" -gt 0 ]; then
  note "$branch has $ahead unpushed commit(s)"
  echo "push $tag"; exit 0
fi
ok "$tag and $branch are on origin"

if ! image_exists "$tag"; then
  note "$(app_image prod):$tag isn't in the registry yet"
  echo "build $tag"; exit 0
fi
ok "$(app_image prod):$tag is built"

if ! has_env staging; then
  note "no staging environment"
  echo "promote $tag"; exit 0
fi
running=$(running_tag staging)
if [ "$running" != "$tag" ]; then
  note "staging runs ${running:-nothing}"
  echo "deploy $tag"; exit 0
fi
ok "staging already runs $tag"
echo "check $tag"
