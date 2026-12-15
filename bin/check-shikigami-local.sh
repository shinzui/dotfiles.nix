#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf 'check-shikigami-local: %s\n' "$*" >&2
  exit 1
}
mode=${1:-}
case "$mode" in
  ""|--live) ;;
  *) fail "Usage: $0 [--live]" ;;
esac
[[ $# -le 1 ]] || fail "Expected at most one argument"

cd "$(dirname "$0")/.."
source bin/local-flake-inputs.sh
load_local_flake_inputs "$PWD" yujin

umask 077
trial=$(mktemp -d /tmp/shikigami.XXXXXXXX)
printf 'Private trial directory: %s\n' "$trial"
started=
stop_cluster() {
  if [[ "$started" ]]; then
    "$pg/pg_ctl" -D "$trial/data" -m fast -w stop
    started=
  fi
}
trap stop_cluster EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export TRIAL_SOCKET="$trial/socket"
export TRIAL_ROLE
TRIAL_ROLE=$(id -un)
nix build --impure --out-link "$trial/profile" --expr '
  let host = (builtins.getFlake (toString ./.)).darwinConfigurations.yujin;
  in import ./tests/shikigami-local.nix {
    pkgs = host.pkgs;
    postgresql = host.config.home-manager.users.shinzui.services.postgresql.package;
    socketDir = builtins.getEnv "TRIAL_SOCKET";
    port = 55432;
    role = builtins.getEnv "TRIAL_ROLE";
  }'
profile="$trial/profile"
nix eval --raw .#darwinConfigurations.yujin \
  ${local_flake_args[@]+"${local_flake_args[@]}"} \
  --apply 'host: "${host.pkgs.shikigami-local}\n${host.config.home-manager.users.shinzui.services.postgresql.package}\n"' \
  > "$trial/host-inputs"
cmp "$trial/host-inputs" "$profile/inputs" || fail "Fixture packages differ from Yujin's"
[[ $(cat "$profile/target") == "host=$TRIAL_SOCKET port=55432 user=$TRIAL_ROLE dbname=shikigami_local" ]] ||
  fail "Unexpected database target"
pg="$profile/postgresql"
"$pg/initdb" -D "$trial/data" --auth=trust --no-locale --encoding=UTF8
mkdir "$TRIAL_SOCKET"
"$pg/pg_ctl" -D "$trial/data" -l "$trial/server.log" \
  -o "-k $TRIAL_SOCKET -p 55432 -c listen_addresses=''" -w start
started=1

catalog() {
  "$pg/psql" -XAt -v ON_ERROR_STOP=1 -h "$TRIAL_SOCKET" -p 55432 -U "$TRIAL_ROLE" -d postgres \
    -c "SELECT datname, pg_get_userbyid(datdba) FROM pg_database WHERE datname = 'shikigami_local'"
}
conflicting_environment() {
  export PG_CONNECTION_STRING='host=/missing dbname=wrong' DATABASE_URL='host=/missing dbname=wrong'
  export PGHOST=/missing PGHOSTADDR=127.0.0.1 PGSERVICE=wrong PGPORT=1 PGUSER=wrong PGDATABASE=wrong
}

databases=$(catalog)
[[ -z "$databases" ]] || fail "Database already exists on fresh cluster"
(
  conflicting_environment
  DRY_RUN=1 "$profile/activate"
)
databases=$(catalog)
[[ -z "$databases" ]] || fail "Dry activation created a database"
(
  conflicting_environment
  "$profile/activate" > "$trial/first.log" || { tail -20 "$trial/first.log"; exit 1; }
  "$profile/activate" > "$trial/repeat.log" || { tail -20 "$trial/repeat.log"; exit 1; }
)
databases=$(catalog)
[[ "$databases" == "shikigami_local|$TRIAL_ROLE" ]] || fail "Expected exactly one owned database"
grep -q 'outcome=applied_now ' "$trial/first.log" || fail "First activation did not apply migrations"
grep -q already_applied "$trial/repeat.log" || fail "Repeat activation did not confirm applied migrations"
if grep -q 'outcome=applied_now ' "$trial/repeat.log"; then
  fail "Repeat activation reapplied migrations"
fi

for phase in first repeat; do
  grep -Fx 'verification ok' "$trial/$phase.log"
  grep -Fx 'live framework and application schema match the embedded snapshots' "$trial/$phase.log"
done

export SHIKIGAMI_TEST_MARKER="$trial/up-called"
broken=$(readlink "$profile/broken")
(
  conflicting_environment
  if "$profile/activate-broken" > "$trial/activation-error.log" 2>&1; then
    fail "Activation accepted an injected verifier failure"
  fi
  grep -F "migration step 'verify-schema' failed (exit 42)" "$trial/activation-error.log"

  if "$profile/start-broken" "$broken" "$trial/gate" > "$trial/gate-error.log" 2>&1; then
    fail "Scheduler accepted a missing gate"
  fi
  grep -F "waiting for verified activation" "$trial/gate-error.log"

  printf '%s\n' "$broken" > "$trial/gate"
  if "$profile/start-broken" "$broken" "$trial/gate" > "$trial/scheduler-error.log" 2>&1; then
    fail "Scheduler accepted an injected verifier failure"
  fi
  grep -F "migration step 'verify-schema' failed (exit 42)" "$trial/scheduler-error.log"
  [[ ! -e "$SHIKIGAMI_TEST_MARKER" ]] || fail "Scheduler reached up before passing verification"
)

if [[ "$mode" == --live ]]; then
  (
    export PATH="$profile/bin:$PATH"
    conflicting_environment
    source tests/shikigami-live.sh
    shikigami_live_trial "$trial" "$pg"
  )
fi

stop_cluster
(
  conflicting_environment
  if "$profile/activate" > "$trial/readiness-error.log" 2>&1; then
    fail "Activation succeeded with the trial cluster stopped"
  fi
  grep -F "Error: PostgreSQL not ready on the managed socket: $TRIAL_SOCKET" "$trial/readiness-error.log"
)
printf 'Passed disposable activation and scheduler gate checks.\n'
