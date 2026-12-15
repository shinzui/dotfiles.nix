{ pkgs, postgresql, socketDir }:

let
  host = pkgs.lib.escapeShellArg socketDir;
  wait = pkgs.writeShellScript "pg-wait-ready" ''
    set -eu
    for ((attempt = 1; attempt <= 30; attempt++)); do
      if ${postgresql}/bin/pg_isready -h ${host} -t 1 >/dev/null 2>&1; then
        exit 0
      fi
      sleep 1
    done
    echo "Error: PostgreSQL not ready on the managed socket: "${host} >&2
    exit 1
  '';
in
{
  inherit wait;

  ensure = pkgs.writeShellScriptBin "pg-ensure-db" ''
    set -euo pipefail
    database="''${1:?Usage: pg-ensure-db <database-name>}"

    echo "Waiting for PostgreSQL..."
    ${wait}

    database_exists() {
      ${postgresql}/bin/psql -XAt -v ON_ERROR_STOP=1 -h ${host} \
        -d "''${PGDATABASE:-postgres}" -v database="$database" <<'SQL'
    SELECT 1 FROM pg_catalog.pg_database WHERE datname::text = :'database';
    SQL
    }

    exists=$(database_exists)
    if [[ "$exists" == 1 ]]; then
      echo "Database '$database' already exists."
    elif ${postgresql}/bin/createdb -h ${host} -- "$database"; then
      echo "Database '$database' created."
    else
      # Another caller can create the same database between the two commands.
      exists=$(database_exists)
      [[ "$exists" == 1 ]]
    fi
  '';
}
