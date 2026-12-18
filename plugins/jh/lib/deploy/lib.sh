# Shared by jh:versions, jh:release, jh:promote and jh:hotfix. Not a skill itself (no SKILL.md).
# Source it from the project's root.
#
# A project fits these skills when it has:
#   _<env>/docker-compose.yml   per environment, pinning registry.digitalocean.com/<registry>/<name>:X.Y.Z
#   bin/push-orchestration      pushes files to a droplet, with --dry-run, --no-push-nginx (everything
#                               a deploy ships), --only-push-{compose,env} and --env=<env> when
#                               there's more than one environment
#   _prod/bin/release           becomes ~/bin/release on each droplet, with --no-follow
# jh:versions needs only the compose files, plus bin/push-orchestration naming the droplet to read
# what's running. The SSH port comes from DEPLOY_PORT= in bin/push-orchestration, else ssh config.
# Optional: _prod/.do-env-state.json (doctl context), _<env>/*.env.example, bin/check-<env>,
# RELEASE-TODO.md on main (the release to-dos release-todo.sh reports).

die()  { printf '\033[0;31mFATAL: %s\033[0m\n' "$1" >&2; exit "${2:-1}"; }
say()  { printf '\033[0;36m===> %s\033[0m\n' "$1"; }
ok()   { printf '\033[0;32m  ✓ %s\033[0m\n' "$1"; }
note() { printf '\033[0;33m  • %s\033[0m\n' "$1"; }

require_project() {
  [ -f bin/push-orchestration ] && [ -f _prod/docker-compose.yml ] ||
    die "Run this from a project's root: it needs bin/push-orchestration and _prod/docker-compose.yml"
}

# What deploying needs on top of require_project (a fully set-up project's bin/ scripts have all of it).
require_deployable() {
  require_project
  local missing=""
  grep -q -- '--dry-run' bin/push-orchestration || missing+=" bin/push-orchestration --dry-run;"
  grep -q -- '--no-push-nginx' bin/push-orchestration || missing+=" bin/push-orchestration --no-push-nginx;"
  grep -q -- '--no-follow' _prod/bin/release || missing+=" _prod/bin/release --no-follow;"
  [ -z "$missing" ] || die "This project can't deploy unattended yet. Add:$missing"
}

# Whether a droplet release failed, from its exit status and its output (a file): a non-zero
# exit, or a step that crashed while the release script carried on. Release scripts ported
# from older projects don't check their `docker compose` steps, so a failed migration still
# ends "Release deployed and started" with exit 0: the output is the only witness. It looks
# for an Elixir crash at the start of a line (`** (MatchError) …`, how a failing
# bin/migrate_domain or seed dies) and Docker's own errors. Prints the lines that matched.
release_failed() { # exit-status output-file
  local status="$1" log="$2" found
  found=$(grep -nE '^\*\* \(|^Error response from daemon|^Error: |no such service' "$log" | head -5)
  [ -n "$found" ] && printf '%s\n' "$found"
  [ "$status" -ne 0 ] || [ -n "$found" ]
}

has_env() { [ -f "_$1/docker-compose.yml" ]; }

# Release tags are X.Y.Z, or vX.Y.Z in projects that tag that way.
is_version() { [[ "$1" =~ ^v?[0-9]+\.[0-9]+\.[0-9]+$ ]]; }

# The app's image is the one from the DigitalOcean registry; sidecars (clamav, …) aren't.
app_image() { grep -m1 -oE 'registry\.digitalocean\.com/[^":[:space:]]+' "_$1/docker-compose.yml"; }

# The release tag an environment's compose file pins, read from a ref when given.
pinned_tag() { # env [git-ref]
  local file="_$1/docker-compose.yml"
  if [ -n "${2:-}" ]; then git show "$2:$file"; else cat "$file"; fi |
    grep -m1 -oE 'registry\.digitalocean\.com/[^":[:space:]]+:v?[0-9]+\.[0-9]+\.[0-9]+' | sed 's/.*://'
}

# Version comparison: is $1 older than $2?
version_lt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }

multi_env() { grep -q -- '--env=' bin/push-orchestration; }

orchestrate() { # env push-orchestration-args...
  local env=$1; shift
  if multi_env; then bin/push-orchestration --env="$env" "$@"; else bin/push-orchestration "$@"; fi
}

# The ssh target (user@host) of an environment's droplet, as bin/push-orchestration uses it:
# from the scp lines its --dry-run prints, or else (one environment only) the one non-root
# user@host it names.
env_host() {
  local host=""
  if grep -q -- '--dry-run' bin/push-orchestration 2>/dev/null; then
    host=$(orchestrate "$1" --only-push-compose --dry-run 2>/dev/null |
      sed -n 's/^scp .* \([^ ]*@[^: ]*\):.*/\1/p' | head -1)
  elif [ -f bin/push-orchestration ] && ! multi_env; then
    host=$(grep -oE '[a-z_][a-z0-9_-]*@[a-z0-9-]+(\.[a-z0-9-]+)+' bin/push-orchestration | grep -v '^root@' | sort -u)
    [ "$(printf '%s\n' "$host" | grep -c .)" -eq 1 ] || host=""
  fi
  [ -n "$host" ] || die "Couldn't find the $1 droplet's ssh target in bin/push-orchestration"
  echo "$host"
}

# The SSH port bin/push-orchestration sets (DEPLOY_PORT), if any; otherwise ssh config decides.
ssh_port() { grep -m1 -oE 'DEPLOY_PORT="?[0-9]+' bin/push-orchestration 2>/dev/null | grep -oE '[0-9]+$'; }

# Runs a command on an environment's droplet, with no terminal and no password prompt.
on_env() { # env command
  local host port
  host=$(env_host "$1") || return 1
  port=$(ssh_port)
  ssh -n -o BatchMode=yes -o ConnectTimeout=10 ${port:+-p "$port"} "$host" "$2"
}

# The env files bin/push-orchestration pushes, one "local remote" pair per line (_prod/app.env ~/.app.env).
env_files() {
  orchestrate "$1" --only-push-env --dry-run 2>/dev/null | sed -n 's/^scp.* \(_[^ ]*\) [^ ]*@[^:]*:\([^ ]*\)$/\1 \2/p'
}

# The release an environment's droplet runs: the tag of its running container from the app's
# image ("" when none is running or the droplet can't be reached).
running_tag() {
  local repo
  repo=$(app_image "$1")
  on_env "$1" "docker ps --format '{{.Image}}'" 2>/dev/null | grep -m1 "^$repo:" | sed 's/.*://'
}

# Whether a tag ever ran on staging, i.e. some commit's _staging/docker-compose.yml pinned it.
ran_on_staging() {
  has_env staging || return 1
  local h
  for h in $(git log --all --format=%H -- _staging/docker-compose.yml); do
    [ "$(pinned_tag staging "$h" 2>/dev/null)" = "$1" ] && return 0
  done
  return 1
}

doctl_context() {
  python3 -c "import json; print(json.load(open('_prod/.do-env-state.json'))['account']['context'])" 2>/dev/null ||
    echo "${DOCTL_CONTEXT:-}"
}

# Whether the registry has the app's image for a tag.
image_exists() { # tag
  local repo ctx
  repo=$(app_image prod)
  ctx=$(doctl_context)
  if [ -n "$ctx" ]; then
    # list-tags ignores --format/--no-header, so match the first column.
    doctl --context "$ctx" registry repository list-tags "${repo##*/}" 2>/dev/null | awk '{print $1}' | grep -qx "$1"
  else
    docker manifest inspect "$repo:$1" >/dev/null 2>&1
  fi
}
