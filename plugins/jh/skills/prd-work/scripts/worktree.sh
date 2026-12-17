#!/usr/bin/env bash
# Managed worktrees for /jh:prd-work. Run from anywhere inside the repository.
#
#   worktree.sh create <name> <branch> <start-point> [<partition>]
#   worktree.sh remove <name> [<partition>]
#   worktree.sh path <name>
#
# Worktrees live beside the main checkout, in <repo>-worktrees/<name>, never
# inside it. `create` checks out <branch> (creating it at <start-point> when it
# doesn't exist locally, tracking it when <start-point> is origin/<x>), copies the
# gitignored files a build needs from the main checkout, and for an Elixir
# project whose test config reads MIX_TEST_PARTITION, creates and migrates that
# partition's test database. `remove` refuses a worktree with uncommitted or
# untracked work, drops the partition's database, and removes the worktree.
set -euo pipefail

die() { echo "worktree.sh: $*" >&2; exit 1; }

# The main checkout is the first entry `git worktree list` gives, wherever this
# runs from.
MAIN=$(git worktree list --porcelain | awk '/^worktree /{print substr($0, 10); exit}')
[ -n "$MAIN" ] || die "not inside a git repository"
ROOT="$(dirname "$MAIN")/$(basename "$MAIN")-worktrees"

wt_path() { echo "$ROOT/$1"; }

# The app whose priv/repo/migrations a test database is created and migrated
# from: an umbrella's first app with migrations, or the project root.
migrations_dir() {
  local dir="$1" found
  found=$(find "$dir/apps" -maxdepth 4 -type d -path '*/priv/repo/migrations' 2>/dev/null | sort | head -1 || true)
  if [ -n "$found" ]; then dirname "$(dirname "$(dirname "$found")")"
  elif [ -d "$dir/priv/repo/migrations" ]; then echo "$dir"
  fi
}

partitioned() { grep -q 'MIX_TEST_PARTITION' "$1/config/test.exs" 2>/dev/null; }

copy_clone() {
  # Copy-on-write clone where the filesystem has it (APFS), a plain copy otherwise.
  cp -Rc "$1" "$2" 2>/dev/null || cp -R "$1" "$2"
}

case "${1:-}" in
  path)
    [ $# -eq 2 ] || die "usage: worktree.sh path <name>"
    wt_path "$2"
    ;;

  create)
    [ $# -ge 4 ] || die "usage: worktree.sh create <name> <branch> <start-point> [<partition>]"
    name="$2"; branch="$3"; start="$4"; partition="${5:-}"
    wt=$(wt_path "$name")
    mkdir -p "$ROOT"
    git -C "$MAIN" fetch -q origin

    if [ ! -d "$wt" ]; then
      if git -C "$MAIN" show-ref -q --verify "refs/heads/$branch"; then
        git -C "$MAIN" worktree add -q "$wt" "$branch"
      else
        git -C "$MAIN" worktree add -q -b "$branch" "$wt" "$start"
      fi
    fi

    case "$start" in
      origin/*) git -C "$wt" branch -q --set-upstream-to="$start" "$branch" ;;
    esac

    # Gitignored files a build or test run needs, copied rather than linked so a
    # worktree never writes back into the main checkout's.
    for f in .envrc config/dev.exs config/test.exs; do
      if [ -f "$MAIN/$f" ] && [ ! -e "$wt/$f" ] && git -C "$MAIN" check-ignore -q "$f"; then
        mkdir -p "$(dirname "$wt/$f")"; cp "$MAIN/$f" "$wt/$f"
      fi
    done
    [ -d "$MAIN/deps" ] && [ ! -d "$wt/deps" ] && copy_clone "$MAIN/deps" "$wt/deps"
    if [ -d "$MAIN/_build" ]; then
      mkdir -p "$wt/_build"
      [ -d "$MAIN/_build/test" ] && [ ! -d "$wt/_build/test" ] && copy_clone "$MAIN/_build/test" "$wt/_build/test"
      for bin in "$MAIN"/_build/*; do
        [ -f "$bin" ] && [ ! -e "$wt/_build/$(basename "$bin")" ] && cp "$bin" "$wt/_build/"
      done
    fi

    if [ -n "$partition" ]; then
      if partitioned "$wt" && app=$(migrations_dir "$wt") && [ -n "$app" ]; then
        (cd "$app" && MIX_ENV=test MIX_TEST_PARTITION="$partition" mix do ecto.create --quiet, ecto.migrate --quiet >/dev/null 2>&1) \
          || die "could not create and migrate the test database for partition $partition"
        echo "test database: partition $partition, created and migrated"
      else
        echo "note: this project's test config doesn't read MIX_TEST_PARTITION; suites in different worktrees share one test database, so never run two at once"
      fi
    fi

    echo "worktree: $wt on $branch"
    ;;

  remove)
    [ $# -ge 2 ] || die "usage: worktree.sh remove <name> [<partition>]"
    name="$2"; partition="${3:-}"
    wt=$(wt_path "$name")
    [ -d "$wt" ] || { echo "no worktree at $wt"; exit 0; }

    [ -z "$(git -C "$wt" status --porcelain)" ] || die "$wt has uncommitted or untracked work; commit or hand it back before removing"

    if [ -n "$partition" ] && partitioned "$wt" && app=$(migrations_dir "$wt") && [ -n "$app" ]; then
      (cd "$app" && MIX_ENV=test MIX_TEST_PARTITION="$partition" mix ecto.drop --quiet >/dev/null 2>&1) || true
      echo "dropped the test database for partition $partition"
    fi

    git -C "$MAIN" worktree remove "$wt"
    rmdir "$ROOT" 2>/dev/null || true
    echo "removed $wt"
    ;;

  *)
    die "usage: worktree.sh create|remove|path ..."
    ;;
esac
