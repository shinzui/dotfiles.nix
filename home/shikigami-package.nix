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
  wrap = name: variable: extra: pkgs.writeShellScript name (''
    ${clearRouting}
    export ${variable}=${escapeShellArg target}
    ${extra}
    exec ${upstream}/bin/${name} "$@"
  '');
  runtime = name: wrap name "PG_CONNECTION_STRING" ''
    export SHIKIGAMI_TRUST_TIER=local-operator
    export SHIKIGAMI_BEHAVIOR_PROVIDER="''${SHIKIGAMI_BEHAVIOR_PROVIDER:-claude-code}"
  '';
  local = runtime "shikigami-local";
  agentRun = runtime "shikigami-agent-run";
  migrate = wrap "shikigami-migrate" "DATABASE_URL" "";

  runMigration = ''
    migrate() {
      local step="$1"
      local status
      ${migrate} "$step" && return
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
      exec "$package/bin/shikigami-local" up
    '';
  };
} ''
  mkdir -p "$out/bin"
  ln -s ${upstream}/share "$out/share"
  ln -s ${upstream}/bin/shikigami-agent-launch "$out/bin/shikigami-agent-launch"
  ln -s ${local} "$out/bin/shikigami-local"
  ln -s ${agentRun} "$out/bin/shikigami-agent-run"
  ln -s ${migrate} "$out/bin/shikigami-migrate"
  ln -s ${init} "$out/bin/shikigami-init"
''
