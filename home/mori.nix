{ config, pkgs, lib, age, ... }:

let
  pg = config.services.postgresql.package;
  pgSocket = config.services.postgresql.socketDir;
  moriLogDir = "${config.home.homeDirectory}/.mori/logs";

  connStr = "host=${pgSocket} dbname=mori";

  # MasterPlan #16 cutover gate: contexts whose writes/reactors route to the
  # kiroku event store (everything else routes to the legacy message-db). All
  # seven contexts flipped 2026-06-13 (runbook: mori repo docs/plans/117).
  # To roll back, set this to "" and `darwin-rebuild switch`.
  moriKirokuContexts = "app,automation_registration,workflow,group,reaction,repository,project";

  # Shared registry the daemon publishes to, and the Shomei issuer it signs in at.
  pushUrl = "https://mori-registry.labs.topagentnetwork.net";
  pushIssuer = "https://auth.labs.topagentnetwork.net";
  pushSecret = age.secrets.mori-push-shomei.path;

  # Labs Hanmoto, which Mori asks to resolve publications URIs
  # (mori://shinzui/mori/plans/353-resolve-hanmoto-publications-and-pinned-revisions-through-mori).
  # Mori authenticates as the Shomei service account in the agenix secret
  # mori-hanmoto-shomei (MORI_HANMOTO_SHOMEI_CLIENT_ID/SECRET), which holds only
  # member and indexer on publication_policy:hanmoto. Its tokens last five
  # minutes, so this needs the client-credentials mode of
  # mori://shinzui/mori/plans/362-authenticate-the-hanmoto-indexer-with-shomei-client-credentials;
  # an older mori ignores these settings and leaves the integration off.
  # Hanmoto admits a machine session only with its agent scope hanmoto:publish.
  # The fallback keeps evaluation working until the dotfiles-private lock carries
  # the secret; the readable check below then leaves the settings unset.
  hanmotoSecret = age.secrets.mori-hanmoto-shomei.path or "/run/agenix/mori-hanmoto-shomei";
  hanmotoEnv = ''
    if [[ -r "${hanmotoSecret}" ]]; then
      set -a
      . "${hanmotoSecret}"
      set +a
      export MORI_HANMOTO_URL="https://hanmoto.labs.topagentnetwork.net"
      export MORI_HANMOTO_AUTH_MODE=shomei
      export MORI_HANMOTO_SHOMEI_ISSUER="${pushIssuer}"
      export MORI_HANMOTO_SHOMEI_SCOPE="hanmoto:publish"
    fi
  '';

  mori-automate-wrapper = pkgs.writeShellScript "mori-automate" ''
    set -euo pipefail
    export MORI_PG_CONNECTION_STRING="${connStr}"
    export MORI_KIROKU_CONTEXTS="${moriKirokuContexts}"

    # mori's automate daemon wraps every RunCommand in `nix develop --command`
    # (mori commit b4310ac), which inherits this ambient PATH and prepends the
    # project devshell. launchd's default PATH is bare (/usr/bin:/bin:...), so
    # without these entries reaction scripts fail to spawn their tools:
    #   - nix default profile -> `nix` itself (to run `nix develop`; otherwise
    #     `nix: posix_spawnp: does not exist`)
    #   - the mori package bin -> `mori` (reactions call `mori path`/`cd`)
    #   - ~/.local/bin         -> `claude` (mls-schema-sync runs `claude -p`)
    #   - /opt/homebrew/bin    -> `codex` and other Homebrew-installed tools
    export PATH="/nix/var/nix/profiles/default/bin:${pkgs.mori}/bin:${config.home.homeDirectory}/.local/bin:/opt/homebrew/bin:$PATH"

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    # Wait for PostgreSQL to be ready
    until ${pg}/bin/pg_isready -h "${pgSocket}" > /dev/null 2>&1; do
      sleep 2
    done

    # Automatic push to the shared tan-ng-labs registry (Mori ExecPlans 336-339;
    # which projects is `mori registry push-policy`, currently namespace tan).
    # The daemon authenticates as the Shomei service account in the agenix
    # secret mori-push-shomei (MORI_PUSH_SHOMEI_CLIENT_ID/SECRET), bound on the
    # registry to a principal with publish on tan. Without the secret it keeps
    # ingesting and does not publish.
    pushArgs=()
    if [[ -r "${pushSecret}" ]]; then
      set -a
      . "${pushSecret}"
      set +a
      export MORI_PUSH_URL="${pushUrl}"
      export MORI_PUSH_AUTH_MODE=shomei
      export MORI_PUSH_SHOMEI_ISSUER="${pushIssuer}"
      pushArgs=(--auto-push)
    else
      echo "mori-automate: ${pushSecret} is unreadable; automatic push is off" >&2
    fi

    exec ${pkgs.mori}/bin/mori automate daemon --ingest-interval 600 "''${pushArgs[@]}"
  '';

  moriApi = import ./mori-api-env.nix;

  # Mori's HTTP API, consumed by rei and mori-rei-app via MORI_API_URL. Binds
  # loopback only, so no MORI_API_TOKEN is needed (Mori ADR 0012).
  mori-serve-wrapper = pkgs.writeShellScript "mori-serve" ''
    set -euo pipefail
    export MORI_PG_CONNECTION_STRING="${connStr}"
    export MORI_KIROKU_CONTEXTS="${moriKirokuContexts}"

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    # Wait for PostgreSQL to be ready
    until ${pg}/bin/pg_isready -h "${pgSocket}" > /dev/null 2>&1; do
      sleep 2
    done

    ${hanmotoEnv}
    exec ${pkgs.mori}/bin/mori serve --host ${moriApi.host} --port ${toString moriApi.port}
  '';

  mori-db-setup = pkgs.writeShellScriptBin "mori-db-setup" ''
    set -euo pipefail
    pg-ensure-db mori

    echo ""
    echo "Database ready! Next: run migrations from the mori dev shell:"
    echo "  cd ~/Keikaku/bokuno/mori-project/mori"
    echo "  PGHOST=${pgSocket} PGDATABASE=mori just run-migrations"
  '';
  mori-zsh-completions = pkgs.runCommand "mori-zsh-completions" { } ''
    MORI_PG_CONNECTION_STRING="host=localhost dbname=mori" ${pkgs.mori}/bin/mori completions zsh > $out
  '';
in
{
  home.packages = [
    pkgs.mori
    mori-db-setup
  ];

  home.file.".zfunc/_mori".source = mori-zsh-completions;

  home.activation.mori-log-dir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${moriLogDir}"
  '';

  # Stop mori agent and wait for process to fully exit before home-manager
  # tries to re-register it. Without this, bootout returns before the process
  # terminates, and the subsequent bootstrap fails with I/O error (code 5).
  #
  # IMPORTANT: Only bootout if the plist actually changed. setupLaunchAgents
  # skips unchanged plists, so booting out unconditionally leaves them unloaded.
  home.activation.mori-stop-agents = lib.hm.dag.entryBefore [ "setupLaunchAgents" ] ''
    stop_and_wait() {
      local label="$1"
      local domain="gui/$(id -u)"
      local newPlist="$newGenPath/LaunchAgents/$label.plist"
      local curPlist="$HOME/Library/LaunchAgents/$label.plist"

      # Only stop if the plist is actually changing
      if cmp -s "$newPlist" "$curPlist"; then
        verboseEcho "$label plist unchanged, skipping stop"
        return
      fi

      if /bin/launchctl print "$domain/$label" &>/dev/null; then
        local pid
        # awk-only (exits 0 on no match) + `|| true`: a loaded-but-not-running
        # agent (crash-looping / mid-restart, no `pid = ` line) makes grep exit 1,
        # which home-manager's `set -euo pipefail` would turn into an aborted switch.
        pid=$(/bin/launchctl print "$domain/$label" 2>/dev/null \
              | /usr/bin/awk '/[[:space:]]pid = /{print $NF; exit}') || true

        verboseEcho "Stopping $label (pid ''${pid:-unknown})..."
        /bin/launchctl bootout "$domain/$label" 2>/dev/null || true

        # Wait for the actual process to die, not just launchd deregistration
        if [ -n "$pid" ]; then
          while kill -0 "$pid" 2>/dev/null; do
            sleep 1
          done
        fi
      fi
    }

    stop_and_wait "com.shinzui.mori-automate"
    stop_and_wait "com.shinzui.mori-serve"
  '';

  # The same Hanmoto settings for interactive mori path, browse and validate.
  programs.zsh.initContent = lib.mkBefore hanmotoEnv;

  programs.zsh.sessionVariables = {
    MORI_PG_CONNECTION_STRING = connStr;
    MORI_KIROKU_CONTEXTS = moriKirokuContexts;
    # Read by the rei CLI's project commands; see home/mori-api-env.nix.
    MORI_API_URL = moriApi.url;
  };

  launchd.agents.mori-serve = {
    enable = true;
    config = {
      Label = "com.shinzui.mori-serve";
      ProgramArguments = [ "${mori-serve-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 15;
      StandardOutPath = "${moriLogDir}/serve.stdout.log";
      StandardErrorPath = "${moriLogDir}/serve.stderr.log";
      EnvironmentVariables = {
        MORI_PG_CONNECTION_STRING = connStr;
        MORI_KIROKU_CONTEXTS = moriKirokuContexts;
      };
    };
  };

  launchd.agents.mori-automate = {
    enable = true;
    config = {
      Label = "com.shinzui.mori-automate";
      ProgramArguments = [ "${mori-automate-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "${moriLogDir}/automate.stdout.log";
      StandardErrorPath = "${moriLogDir}/automate.stderr.log";
      EnvironmentVariables = {
        MORI_PG_CONNECTION_STRING = connStr;
        MORI_KIROKU_CONTEXTS = moriKirokuContexts;
      };
    };
  };
}
