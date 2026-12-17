#!/usr/bin/env bash
# Runs a project's tests in one worktree, one app at a time, never from an
# umbrella root (which can exhaust database connections).
#
#   suite.sh <worktree> <partition|-> <log-dir> [<app>...]
#
# With no apps, runs every app under apps/ (an umbrella) or the project itself.
# `-` runs without MIX_TEST_PARTITION. Writes <log-dir>/<app>.log per app and
# appends "PASS <app>" or "FAIL <app>: <result line>" to <log-dir>/summary.txt.
# Exits non-zero when any app fails.
set -uo pipefail

[ $# -ge 3 ] || { echo "usage: suite.sh <worktree> <partition|-> <log-dir> [<app>...]" >&2; exit 2; }
wt="$1"; partition="$2"; logs="$3"; shift 3
mkdir -p "$logs"

apps=("$@")
if [ ${#apps[@]} -eq 0 ]; then
  if [ -d "$wt/apps" ]; then
    while IFS= read -r d; do apps+=("$(basename "$d")"); done < <(find "$wt/apps" -mindepth 1 -maxdepth 1 -type d | sort)
  else
    apps=(.)
  fi
fi

env_prefix=()
[ "$partition" != "-" ] && env_prefix=(env "MIX_TEST_PARTITION=$partition")

failed=0
for app in "${apps[@]}"; do
  dir="$wt/apps/$app"; [ "$app" = "." ] && dir="$wt"
  label=$(basename "$(cd "$dir" && pwd)")
  if (cd "$dir" && "${env_prefix[@]}" mix test > "$logs/$label.log" 2>&1); then
    echo "PASS $label" >> "$logs/summary.txt"
  else
    failed=1
    result=$(grep -E '^Result:|[0-9]+ tests?, [0-9]+ failures?' "$logs/$label.log" | tail -1)
    echo "FAIL $label: $result" >> "$logs/summary.txt"
  fi
done
exit $failed
