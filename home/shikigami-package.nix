{ pkgs, upstream, postgresql, socketDir, port, role }:

let
  inherit (pkgs.lib) escapeShellArg;
  dbName = "shikigami_local";
  libpqValue = value:
    if builtins.match "[a-zA-Z0-9_./-]+" value != null then value
    else "'${builtins.replaceStrings [ "\\" "'" ] [ "\\\\" "\\'" ] value}'";
  target = "host=${libpqValue socketDir} port=${toString port} user=${libpqValue role} dbname=${dbName}";
  database = import ./pg-ensure-db.nix { inherit pkgs postgresql socketDir; };

  clearRouting = ''
    unset PGHOST PGHOSTADDR PGSERVICE PGSERVICEFILE PGSYSCONFDIR PGPORT PGUSER PGDATABASE PGOPTIONS
  '';
  maintenanceEnvironment = clearRouting + ''
    export PGPORT=${toString port} PGUSER=${escapeShellArg role} PGDATABASE=postgres
  '';
  # The one installed command. `shikigami db` reads DATABASE_URL and the other
  # planes read PG_CONNECTION_STRING.
  shikigami = pkgs.writeShellScript "shikigami" ''
    ${clearRouting}
    export PG_CONNECTION_STRING=${escapeShellArg target}
    export DATABASE_URL=${escapeShellArg target}
    export SHIKIGAMI_TRUST_TIER=local-operator
    export SHIKIGAMI_BEHAVIOR_PROVIDER="''${SHIKIGAMI_BEHAVIOR_PROVIDER:-claude-code}"
    exec ${upstream}/bin/shikigami "$@"
  '';

  runMigration = ''
    migrate() {
      local step="$1"
      local status
      ${shikigami} db "$step" && return
      status=$?
      echo "shikigami: migration step '$step' failed (exit $status)" >&2
      return "$status"
    }
  '';

  init = pkgs.writeShellScript "shikigami-init" ''
    set -euo pipefail
    ${maintenanceEnvironment}
    ${database.ensure}/bin/pg-ensure-db ${dbName}
    ${runMigration}
    migrate up
    migrate verify
    migrate verify-schema
  '';
in
pkgs.runCommand "shikigami-local-managed" {
  passthru = {
    inherit target;
    activation = "run ${init}";
    scheduler = pkgs.writeShellScript "shikigami-scheduler" ''
      set -euo pipefail
      package="$1"
      gate="$2"

      if [[ ! -r "$gate" ]] || [[ "$(<"$gate")" != "$package" ]]; then
        echo "shikigami: waiting for verified activation" >&2
        exit 1
      fi

      ${maintenanceEnvironment}
      ${database.wait}
      ${runMigration}
      migrate verify
      migrate verify-schema

      # Activation can close the gate while a verification is in flight.
      if [[ ! -r "$gate" ]] || [[ "$(<"$gate")" != "$package" ]]; then
        exit 1
      fi
      exec "$package/bin/shikigami" local up
    '';
  };
} ''
  mkdir -p "$out/bin"
  ln -s ${upstream}/share "$out/share"
  ln -s ${shikigami} "$out/bin/shikigami"
  ln -s ${init} "$out/bin/shikigami-init"
''
