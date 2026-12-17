# bin/ Scripts Reference

All scripts go in `bin/` and must be `chmod +x`. Lines marked `# <-- {VARIABLE}` contain project-specific values to substitute.

## `bin/shared/all` — Common bash utilities

```bash
#!/usr/bin/env bash

function announce(){
  echo -e "\033[0;36m===> $1\033[00m"
}

function header(){
  echo -e "\033[0;36m===========================================================\033[00m"
  echo -e "\033[0;36m=   $1 \033[00m"
  echo -e "\033[0;36m===========================================================\033[00m"
}

function error(){
  echo -e "\033[0;31m$1\033[00m"
}

function success(){
  echo -e "\033[0;32m$1\033[00m"
}

function warn(){
  echo -e "\033[0;33m$1\033[00m"
}

function die(){
  echo -e "\033[0;31mFATAL: $1\033[00m"
  exit $2
}

function step(){
  echo -e "\033[0;35m=== $1\033[00m"
}

function separator() {
  echo ""
  echo "==============================================="
  echo ""
}

function display_time {
  local T=$1
  local D=$((T/60/60/24))
  local H=$((T/60/60%24))
  local M=$((T/60%60))
  local S=$((T%60))
  (( $D > 0 )) && printf '%d days ' $D
  (( $H > 0 )) && printf '%d hours ' $H
  (( $M > 0 )) && printf '%d minutes ' $M
  (( $D > 0 || $H > 0 || $M > 0 )) && printf 'and '
  printf '%d seconds\n' $S
}

function die_on_sigint(){
  trap 'kill 0' INT
}

function ensure_param() {
  name=$1
  value=$2

  if [ -z "$value" ]
  then
    echo -e "\033[0;33mPlease provide parameter: $name\033[00m"
    echo -e $USAGE
    exit 1
  fi
}

function set_env_from_app() {
  app=$1

  if [ "$app" == "system_test" ]; then
    env="system"
  else
    env="test"
  fi
}

function wait_on_db_alive {
  port=$1

  announce "Waiting for DB to be alive"

  psql -lqt -h 127.0.0.1 -p $port -U postgres | cut -d \| -f 1 | grep -qw postgres
  while [ $? -ne 0 ]; do
    warn "Trying again ..."
    sleep 2
    psql -lqt -h 127.0.0.1 -p $port -U postgres | cut -d \| -f 1 | grep -qw postgres
  done
}

function element_in() {
  local e match="$1"
  shift
  for e; do [[ "$e" == "$match" ]] && return 0; done
  return 1
}

function notify_success() {
  notify-send -i thumbs-up "$1"
}

function notify_error() {
  notify-send -i red-x "$1"
}

function print_usage() {
  usage=$1
  echo ""
  echo Usage:
  echo -e "  $usage"
}

function check_for_jq() {
  if ! [ -x "$(command -v jq)" ]; then
    die "jq, a bash-only JSON parser, not installed. Please run: brew install jq jsmin httpie"
  fi
}
```

## `bin/shared/test` — Test runner helper functions

```bash
#!/usr/bin/env bash

run_coverage_for_current_app() {
  if [ -f coveralls.json ]; then
    echo ""
    step "Test Coverage"
    if [ "$#" -ne 1 ]; then
      MIX_ENV=$env mix coveralls.html $coveralls_args
    else
      MIX_ENV=$env iex -S mix coveralls.html $coveralls_args
    fi
  fi
}

# Pass anything to trigger iex support
run_tests_for_current_app() {
  use_iex=$1
  use_iex=${use_iex:-false}

  if [ -f test/test_helper.exs ]; then
    echo ""
    if $use_iex; then
      MIX_ENV=$env iex -S mix test $exunit_args
    else
      MIX_ENV=$env mix test $exunit_args
    fi
  fi
}
```

## `bin/shared/setup` — OS-level setup helpers

```bash
#!/usr/bin/env bash

function ensure_installed() {
  announce "Ensuring $1 installed"

  sudo dnf list installed | grep $1 1>/dev/null

  if [ $? -ne 0 ]; then
    step "Installing $1 ..."
    sudo dnf -y install $1
  else
    step "$1 is already installed"
  fi
}

function install_docker_engine {
  sudo tee /etc/yum.repos.d/docker.repo <<-DONE
[dockerrepo]
name=Docker Repository
baseurl=https://yum.dockerproject.org/repo/main/fedora/\$releasever/
enabled=1
gpgcheck=1
gpgkey=https://yum.dockerproject.org/gpg
DONE

  ensure_installed docker-engine
}
```

## `bin/shared/digital_ocean` — DigitalOcean DB connection helpers

```bash
#!/usr/bin/env bash

function make_db_connection_uri() {
  db_protocol=$1
  user_name=$2
  user_password=$3
  hostname=$4
  port=$5
  db_name=$6
  require_ssl=$7

  ssl_part=$([ "$require_ssl" = true ] && echo "?sslmode=require" || echo "")

  echo "$db_protocol://$user_name:$user_password@$hostname:$port/$db_name$ssl_part"
}

function get_prod_db_entry_json() {
  json=`doctl dbs list --output json`
  json_min=`echo "$json" | jsmin`

  db_json="$(echo "$json_min" | jq ".[] | select(.tags | index(\"prod\"))")"
  echo "$db_json"
}

function get_prod_db_info() {
  current_db_name=$1

  db_json=$(get_prod_db_entry_json)

  db_uuid="$(echo "$db_json" | jq -r ".id")"
  db_cluster_name="$(echo "$db_json" | jq -r ".name")"
  hostname="$(echo "$db_json" | jq -r ".connection.host")"
  do_admin_user_name="$(echo "$db_json" | jq -r ".connection.user")"
  do_admin_user_password="$(echo "$db_json" | jq -r ".connection.password")"
  db_port="$(echo "$db_json" | jq -r ".connection.port")"
  db_protocol="$(echo "$db_json" | jq -r ".connection.protocol")"
  db_require_ssl="$(echo "$db_json" | jq -r ".connection.ssl")"

  db_uri_for_admin_default_db="$(make_db_connection_uri "$db_protocol" "$do_admin_user_name" "$do_admin_user_password" "$hostname" "$db_port" "defaultdb" "$db_require_ssl")"
  db_uri_for_admin_current_db="$(make_db_connection_uri "$db_protocol" "$do_admin_user_name" "$do_admin_user_password" "$hostname" "$db_port" "$current_db_name" "$db_require_ssl")"

  local db_info=()
  db_info[0]=$db_uuid
  db_info[1]=$hostname
  db_info[2]=$db_cluster_name
  db_info[3]=$do_admin_user_name
  db_info[4]=$do_admin_user_password
  db_info[5]=$db_port
  db_info[6]=$db_protocol
  db_info[7]=$db_require_ssl
  db_info[8]=$db_uri_for_admin_default_db
  db_info[9]=$db_uri_for_admin_current_db

  echo "${db_info[@]}"
}
```

## `bin/start` — Start everything

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

me=`basename $0`
CREATE_DB=true
DB=true
MIGRATE=true
SEED=true
APP=true
env=dev
node_name="{APP_NAME}@127.0.0.1"                                    # <-- {APP_NAME}

for i in "$@"
do
case $i in
    --app)
    CREATE_DB=false
    DB=false
    MIGRATE=false
    SEED=false
    shift
    ;;
    --env=*)
      env="${i#*=}"
      shift
      ;;
    --node-name=*)
      node_name="${i#*=}"
      shift
      ;;
    --services)
    CREATE_DB=false
    APP=false
    MIGRATE=false
    SEED=false
    shift
    ;;
    --no-migrate)
    MIGRATE=false
    shift
    ;;
    --no-seed)
    SEED=false
    shift
    ;;
    --no-db)
    DB=false
    shift
    ;;
    --no-db-prep)
    CREATE_DB=false
    MIGRATE=false
    SEED=false
    ;;
    --no-app)
    APP=false
    shift
    ;;
    --simple)
    CREATE_DB=false
    MIGRATE=false
    SEED=false
    shift
    ;;
    --help|-h)
    echo Usage:
    echo "  $me"
    exit
    ;;
    *)
    echo Arguments '"'$@'"' not recognized
    echo Try:
    echo "  $me --help"
    exit
    ;;
esac
done

echo -e "\033[0;36m{APP_TITLE} starting ...\033[00m"                 # <-- {APP_TITLE}
echo -e "  \033[0;36mEnvironment:\033[00m \033[0;35m$env\033[00m"
echo -e "  \033[0;36mNode name:\033[00m $node_name"
echo -e "  \033[0;36mApp Server:\033[00m $APP"
echo -e "  \033[0;36mDB Container:\033[00m $DB"
echo -e "  \033[0;36mMigrate DB:\033[00m $MIGRATE"
echo -e "  \033[0;36mSeed DB:\033[00m $SEED"
echo ""

if $DB ; then
  source $current_dir/start-db
fi

announce "Compiling apps"
mix compile

wait_on_db_alive {DB_PORT}                                           # <-- {DB_PORT}

if $CREATE_DB ; then
  source $current_dir/create-dbs
fi
if $MIGRATE ; then
  source $current_dir/migrate --apps=domain
fi
if $SEED ; then
  source $current_dir/seed --apps=domain
fi

if $APP ; then
  announce "Starting all umbrella apps"
  MIX_ENV=$env iex --name "$node_name" -S mix phx.server
fi
```

## `bin/start-db` — Start PostgreSQL container

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

os=${OSTYPE//[0-9.]/}

announce "Ensuring Docker PostgreSQL container started"

case $os in
  darwin*)
    docker compose up -d db
    ;;
  *)
    docker compose up -d db
    ;;
esac
```

## `bin/test` — Run tests

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all
source $current_dir/shared/test

die_on_sigint

USAGE="test --apps=[APP1,APP2,...] --exclude-apps[APP1,APP2,...] --[focus|no-compile|no-system|only-system|pry|watch|notify] [EXUNIT_ARGS]

apps         - When specified, limits the test run to the specified comma-separated applications.
exclude-apps - When specified, excludes the specified comma-separated applications from the test run.
focus        - When specified, runs focused tests (default:false).
no-compile   - When specified, skips compilation step (default:false).
pry          - When specified, runs the tests in an IEx session so that pry statements will be honored (default:false).
watch        - Requires notify-send. When specified, watches for file changes and runs tests using the specified options until manually exited (default:false).
notify       - Requires inotify-wait. When specified, sends a desktop notification with the result of each run (default:false).


Examples:

# Run all tests
bin/test

# Run only tests for domain
bin/test --apps=domain

# Run only tests for domain and web_app
bin/test --apps=domain,web_app

# Run specific test file
bin/test --apps=domain test/domain/projects_test.exs"

positional=()

me=`basename $0`
test_failure_apps_file="./tmp/test_failure_apps"
all=false
apps=()
build_assets=true
excl_apps=()
compile=true
focus=false
pry=false
watch=false
notify=false
compilation_success=true
write_result=true
rerun_failed=false
only_tests=false

for i in "$@"
do
case $i in
    --apps=*)
    passed_apps="${i#*=}"
    for app in ${passed_apps//,/ }; do
      apps+=("$app")
    done
    shift
    ;;
    --exclude-apps=*)
    excl_apps+=("${i#*=}")
    for app in ${excl_apps//,/ }; do
      excl_apps+=("$app")
    done
    shift
    ;;
    --focus)
    focus=true
    shift
    ;;
    --no-build-assets)
    build_assets=false
    shift
    ;;
    --no-compile)
    compile=false
    shift
    ;;
    --pry)
    pry=true
    shift
    ;;
    --watch)
    watch=true
    shift
    ;;
    --notify)
    notify=true
    shift
    ;;
    --no-write-result)
    write_result=false
    shift
    ;;
    --only-tests)
    only_tests=true
    shift
    ;;
    -r|--rerun-failed)
    rerun_failed=true
    shift
    ;;
    --help|-h)
    echo "Runs tests for the specified apps (all by default)"
    echo ""
    echo Usage:
    echo -e "  $USAGE"
    exit
    ;;
    *)
    positional+=("$1")
    shift
    ;;
esac
done

set -- "${positional[@]}"

# Maybe rerun only failed
if $rerun_failed && [ -e "$test_failure_apps_file" ]; then
  all=false
  failed_apps=$(cat "$test_failure_apps_file" |tr "\n" " ")
  for app in ${failed_apps// / }; do
    apps+=("$app")
  done
fi

# Run all apps by default
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d *))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

# Determine which test types to run
test_types="only tests"

# Display which apps will be tested
if $all; then
  echo "Running $test_types for all apps"
else
  echo "Running $test_types for:"
  printf '%s\n' "${apps[@]}"
fi

# Handle pry
if $pry; then
  if [ $all ]; then
    warn "*** Will NOT pry due to running all apps"
    pry=false
  fi
fi

# Set exunit args
if $focus; then
  exunit_args="--only=focus ${@:1:99}"
else
  exunit_args="${@:1:99}"
fi

function handle_compilation() {
  if [ $? -ne 0 ]; then
    compilation_success=false
    if $watch; then
      error "Compilation failed"
      separator
      if $notify; then
        notify_error "Compilation failed"
      fi
    else
      if $notify; then
        notify_error "Compilation failed"
      fi
      die 'Compilation failed'
    fi
  fi
}

function run_tests() {
  local start_time=`date +%s`
  local problem_apps=()

  compilation_success=true

  separator

  # Maybe compile apps
  if $compile; then
    announce "Compiling test"
    MIX_ENV=test mix compile
    handle_compilation
  fi

  if ! $compilation_success; then
    return 1
  fi

  # Run apps
  for app in ${apps[@]}; do
    echo ""
    set_env_from_app $app
    announce "$app (env: $env)"
    (
      die_on_sigint
      cd apps/$app
      run_tests_for_current_app $pry
    )
    if [ $? -ne 0 ]; then
      problem_apps+=("$app")
    fi
  done

  separator

  end_time=`date +%s`
  runtime=$((end_time-start_time))
  printf "Total Runtime: "
  display_time $runtime

  # Output results
  echo ""
  rm -f "$test_failure_apps_file"
  if [ ${#problem_apps[@]} -eq 0 ]; then
    success "Passed!"
    if $notify; then
      notify_success "Passed!"
      return 0
    fi
    if ! $watch; then
      exit 0
    fi
  else
    error "Failures in:"
    mkdir -p "${test_failure_apps_file%/*}" && touch "$test_failure_apps_file"
    for app in ${problem_apps[@]}; do
      error $app
      echo "$app" >> "$test_failure_apps_file"
    done
    if $notify; then
      notify_error "Failed for ${#problem_apps[@]} app(s)"
      return 1
    fi
    if ! $watch; then
      exit 1
    fi
  fi
}

if $watch; then
  separator
  announce "Watching apps directory..."
  inotifywait -q -r -m -e close_write,moved_to,create "$current_dir/../apps/" |
  while read -r path event filename; do
    run_tests
  done
else
  run_tests
fi
```

## `bin/coverage` — Test coverage

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

USAGE="coverage [OPTIONS] [MIX_TEST_ARGS]

Options:
  --apps=APP1,APP2,...      Limit coverage to specified comma-separated apps
  --exclude-apps=APP1,...   Exclude specified comma-separated apps from coverage
  --html                    Generate HTML report (default: console output)
  --detail                  Show detailed line-by-line coverage
  --json                    Generate JSON output (for CI integration)
  --umbrella                Run umbrella-wide combined coverage (see Modes below)
  --no-compile              Skip compilation step
  --help, -h                Show this help message

All other arguments are passed through to mix coveralls/mix test.

Modes:
  DEFAULT (per-app)         Runs each app separately, shows coverage per app
                            Example output: domain=19.4%, web_app=2.2%

  --umbrella (combined)     Runs all tests together, shows ONE combined total
                            Example output: [TOTAL] 8.7% (entire codebase)
                            Use this for CI metrics or overall codebase health

Examples:

  # Per-app coverage (runs each app separately)
  bin/coverage                          # All apps, console output
  bin/coverage --html                   # All apps, HTML report per app
  bin/coverage --apps=domain            # Single app
  bin/coverage --apps=domain,web_app    # Multiple specific apps

  # Umbrella coverage (single combined report)
  bin/coverage --umbrella               # Combined console output
  bin/coverage --umbrella --html        # Combined HTML report (for overall codebase view)
  bin/coverage --umbrella --json        # Combined JSON (for CI badge/metrics)

  # With test filters (passed through to mix test)
  bin/coverage --apps=domain test/domain/projects_test.exs
  bin/coverage --apps=domain --only focus"

positional=()

apps=()
excl_apps=()
compile=true
output_type="console"  # console, html, detail, json
umbrella=false
all=false

for i in "$@"
do
case $i in
    --apps=*)
    passed_apps="${i#*=}"
    for app in ${passed_apps//,/ }; do
      apps+=("$app")
    done
    shift
    ;;
    --exclude-apps=*)
    passed_excl="${i#*=}"
    for app in ${passed_excl//,/ }; do
      excl_apps+=("$app")
    done
    shift
    ;;
    --html)
    output_type="html"
    shift
    ;;
    --detail)
    output_type="detail"
    shift
    ;;
    --json)
    output_type="json"
    shift
    ;;
    --umbrella)
    umbrella=true
    shift
    ;;
    --no-compile)
    compile=false
    shift
    ;;
    --help|-h)
    echo "Runs test coverage for specified apps (all by default)"
    echo ""
    echo "Usage:"
    echo -e "  $USAGE"
    exit 0
    ;;
    *)
    positional+=("$1")
    shift
    ;;
esac
done

set -- "${positional[@]}"

# Determine coveralls command based on output type
case $output_type in
    html)
    coveralls_cmd="coveralls.html"
    ;;
    detail)
    coveralls_cmd="coveralls.detail"
    ;;
    json)
    coveralls_cmd="coveralls.json"
    ;;
    *)
    coveralls_cmd="coveralls"
    ;;
esac

# Run all apps by default (unless umbrella mode)
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d */ | sed 's/\///g'))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array to remove gaps from unset
new_apps=()
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run coverage on"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

# Build passthrough args
passthrough_args="${@:1:99}"

function run_coverage() {
  local start_time=$(date +%s)
  local problem_apps=()

  separator

  # Maybe compile
  if $compile; then
    announce "Compiling test environment"
    MIX_ENV=test mix compile
    if [ $? -ne 0 ]; then
      die "Compilation failed"
    fi
  fi

  # Umbrella mode - run combined coverage
  if $umbrella; then
    announce "Running umbrella-wide coverage"
    echo ""
    MIX_ENV=test mix $coveralls_cmd --umbrella $passthrough_args
    local result=$?

    separator

    if [ $result -eq 0 ]; then
      success "Coverage complete!"
      if [ "$output_type" == "html" ]; then
        echo ""
        echo "HTML report: cover/excoveralls.html"
      fi
    else
      error "Coverage failed"
    fi

    return $result
  fi

  # Per-app mode
  if $all; then
    echo "Running coverage for all apps"
  else
    echo "Running coverage for:"
    printf '  %s\n' "${apps[@]}"
  fi
  echo ""

  for app in ${apps[@]}; do
    announce "$app"

    # Check if app has tests
    if [ ! -d "./apps/$app/test" ]; then
      warn "  No test directory, skipping"
      continue
    fi

    # Run coverage for this app
    MIX_ENV=test mix $coveralls_cmd apps/$app/test $passthrough_args

    if [ $? -ne 0 ]; then
      problem_apps+=("$app")
    fi
    echo ""
  done

  separator

  local end_time=$(date +%s)
  local runtime=$((end_time-start_time))
  printf "Total Runtime: "
  display_time $runtime

  # Output results
  echo ""
  if [ ${#problem_apps[@]} -eq 0 ]; then
    success "Coverage complete!"
    if [ "$output_type" == "html" ]; then
      echo ""
      echo "HTML report: cover/excoveralls.html"
    fi
    exit 0
  else
    error "Coverage issues in:"
    for app in ${problem_apps[@]}; do
      error "  $app"
    done
    exit 1
  fi
}

run_coverage
```

## `bin/migrate` — Run migrations

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

apps=()
env=dev

for i in "$@"
do
case $i in
    --apps=*)
      passed_apps="${i#*=}"
      for app in ${passed_apps//,/ }; do
        apps+=("$app")
      done
      shift
      ;;
    --env=*|-e=*)
      env=`echo $i | sed 's/[-a-zA-Z0-9]*=//'`
      shift
      ;;
    --exclude-apps=*)
      excl_apps+=("${i#*=}")
      for app in ${excl_apps//,/ }; do
        excl_apps+=("$app")
      done
      shift
      ;;
esac
done

# Run all apps by default
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d *))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

for app in ${apps[@]}; do
  announce "Migrating $app DB for $env"
  (
    die_on_sigint
    cd apps/$app && MIX_ENV=$env mix ecto.migrate
  )
done
```

## `bin/seed` — Run seeds

Seeds are only run for the domain app (which owns all schemas and seed data).

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

apps=()
env=dev
tags=base

for i in "$@"
do
case $i in
    --apps=*)
      passed_apps="${i#*=}"
      for app in ${passed_apps//,/ }; do
        apps+=("$app")
      done
      shift
      ;;
    --env=*|-e=*)
      env=`echo $i | sed 's/[-a-zA-Z0-9]*=//'`
      shift
      ;;
    --exclude-apps=*)
      excl_apps+=("${i#*=}")
      for app in ${excl_apps//,/ }; do
        excl_apps+=("$app")
      done
      shift
      ;;
    --tags=*)
      tags="${i#*=}"
      shift
      ;;
esac
done

# Run all apps by default
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d *))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

if [[ "${apps[*]}" =~ "domain" ]]; then
  announce "Seeding domain DB for $env"
  (
    die_on_sigint
    cd apps/domain && mix run priv/repo/seeds.exs
  )
fi
```

## `bin/create-dbs` — Create databases

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

apps=()
env=dev

for i in "$@"
do
case $i in
    --apps=*)
      passed_apps="${i#*=}"
      for app in ${passed_apps//,/ }; do
        apps+=("$app")
      done
      shift
      ;;
    --env=*|-e=*)
      env=`echo $i | sed 's/[-a-zA-Z0-9]*=//'`
      shift
      ;;
    --exclude-apps=*)
      excl_apps+=("${i#*=}")
      for app in ${excl_apps//,/ }; do
        excl_apps+=("$app")
      done
      shift
      ;;
esac
done

# Run all apps by default
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d *))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

for app in ${apps[@]}; do
  announce "Creating $app DB for $env"
  (
    die_on_sigint
    cd apps/$app && MIX_ENV=$env mix ecto.create
  )
done
```

## `bin/drop-dbs` — Drop databases

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

apps=()
env=dev

for i in "$@"
do
case $i in
    --apps=*)
      passed_apps="${i#*=}"
      for app in ${passed_apps//,/ }; do
        apps+=("$app")
      done
      shift
      ;;
    --env=*|-e=*)
      env=`echo $i | sed 's/[-a-zA-Z0-9]*=//'`
      shift
      ;;
    --exclude-apps=*)
      excl_apps+=("${i#*=}")
      for app in ${excl_apps//,/ }; do
        excl_apps+=("$app")
      done
      shift
      ;;
    --help|-h)
      echo Usage:
      echo "  $me"
      exit
      ;;
    *)
      echo Arguments '"'$@'"' not recognized
      echo Try:
      echo "  $me --help"
      exit
      ;;
esac
done

# Run all apps by default
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d *))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

for app in ${apps[@]}; do
  announce "Dropping $app DB for $env"
  (
    die_on_sigint
    cd apps/$app && MIX_ENV=$env mix ecto.drop
  )
done
```

## `bin/recreate-dbs` — Drop, create, migrate, seed

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

apps=()
env=dev
seed=true
tags=base

for i in "$@"
do
case $i in
    --apps=*)
      passed_apps="${i#*=}"
      for app in ${passed_apps//,/ }; do
        apps+=("$app")
      done
      shift
      ;;
    --env=*|-e=*)
      env=`echo $i | sed 's/[-a-zA-Z0-9]*=//'`
      shift
      ;;
    --exclude-apps=*)
      excl_apps+=("${i#*=}")
      for app in ${excl_apps//,/ }; do
        excl_apps+=("$app")
      done
      shift
      ;;
    --no-seed)
      seed=false
      shift
      ;;
    --tags=*)
      tags="${i#*=}"
      shift
      ;;
    --help|-h)
      echo Usage:
      echo "  $me"
      exit
      ;;
    *)
      echo Arguments '"'$@'"' not recognized
      echo Try:
      echo "  $me --help"
      exit
      ;;
esac
done

# Run all apps by default
if [ ${#apps[@]} -eq 0 ]; then
  all=true
  apps=($(cd apps && ls -d *))
fi

# Maybe exclude apps
for excl_app in ${excl_apps[@]}; do
  all=false
  for i in ${!apps[@]}; do
    if [[ ${apps[i]} = $excl_app ]]; then
      unset 'apps[i]'
    fi
  done
done

# Reset apps array
for i in "${!apps[@]}"; do
  new_apps+=( "${apps[i]}" )
done
apps=("${new_apps[@]}")
unset new_apps

# Exit if apps array is empty
if [ ${#apps[@]} -eq 0 ]; then
  announce "No apps to run"
  exit 0
fi

# Exit if apps array contains an invalid app name
for app in ${apps[@]}; do
  if [ ! -d "./apps/$app" ]; then
    die "Unknown app: $app"
  fi
done

printf -v apps_arg '%s,' "${apps[@]}"

source $current_dir/drop-dbs --apps=`echo "${apps_arg%,}"` --env=$env
source $current_dir/create-dbs --apps=`echo "${apps_arg%,}"` --env=$env
source $current_dir/migrate --apps=`echo "${apps_arg%,}"` --env=$env

if [ "$env" != "test" ];then
  if $seed; then
    source $current_dir/seed --apps=`echo "${apps_arg%,}"` --env=$env --tags=$tags
  fi
fi
```

## `bin/db` — PostgreSQL client

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

connect=false
db_user=postgres

USAGE="$0

You must provide the password in the environment variable PGPASSWORD.

Options:

db-user - The user to log into the DB as (default: postgres)
cmd     - The command to execute
connect - Instead of executing a command, connect to the DB REPL
env     - The environment (dev, prod)
"

for i in "$@"
do
  case $i in
    --db-user=*)
        db_user="${i#*=}"
        shift
        ;;
    --connect)
        connect=true
        ;;
    --cmd=*)
        cmd="${i#*=}"
        shift
        ;;
    --env=*)
        env="${i#*=}"
        shift
        ;;
    --help|-h)
        echo ""
        echo "Query the dev or prod DBs."
        print_usage "$USAGE"
        exit
        ;;
  esac
done

ensure_param "env" $env

echo ""

if [ "$env" = "dev" ]; then

  database={DB_NAME_DEV}                                             # <-- {DB_NAME_DEV}
  host=127.0.0.1
  port={DB_PORT}                                                     # <-- {DB_PORT}
  user=$db_user

  if $connect;
  then
    psql -h $host -p $port -U $user -d $database
  else
    ensure_param "cmd" $cmd
    psql -h $host -p $port -U $user -d $database -c "$cmd"
  fi

fi
```

## `bin/apply-example-files` — Copy example files to actual config

```bash
#!/usr/bin/env bash

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

COMPILE=true
for i in "$@"
do
case $i in
  --no-compile)
  COMPILE=false
  ;;
esac
done

pattern="*.example"

apply_example_files() {
  path=$1
  pattern=$2
  example_files=`find $path -name "$pattern" -print`
  for source in $example_files; do
    dest=${source%.*}
    echo "$source -> $dest"
    cp $source $dest
  done
}

echo ""
announce "Applying root example config files"
apply_example_files config $pattern

apps=`ls -1 apps`

for app in $apps; do
  echo ""
  announce "Applying $app example config files"
  (
    cd apps/$app
    apply_example_files . $pattern
  )
done

if $COMPILE ; then
  MIX_ENV=dev mix compile --force
  MIX_ENV=test mix compile --force
fi
```

## `bin/capture-example-files` — Copy actual config to example files

```bash
#!/usr/bin/env bash

capture_example_files() {
  example_files=`ls -1 config/$pattern 2>/dev/null`
  for dest in $example_files; do
    source=${dest%.*}
    echo "$source -> $dest"
    cp $source $dest
  done
}

current_dir="$(dirname "$0")"
source $current_dir/shared/all

die_on_sigint

env=$1
env=${env:-all}
app=$2
app=${app:-all}

USAGE="Usage:\n  capture-example-files ENV APP"

if [ "$env" == "all" ]; then
  pattern="*.example"
else
  pattern="$env.*.example"
fi

if [ "$app" == "all" ]; then
  apps=`ls -1 apps`
else
  apps=($app)
fi

if [ "$app" == "all" ]; then
  announce "Capturing config files for root"
  capture_example_files
fi

for app in $apps; do
  echo ""
  announce "Capturing config files for $app"
  (
    die_on_sigint
    cd apps/$app
    capture_example_files
  )
done
```
