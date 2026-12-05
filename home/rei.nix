{ config, pkgs, lib, age, ... }:

let
  pg = config.services.postgresql.package;
  pgSocket = config.services.postgresql.socketDir;
  reiBin = "${pkgs.rei}/bin/rei";
  reiLogDir = "${config.home.homeDirectory}/.rei/logs";
  agentCliPath = "${config.home.homeDirectory}/.local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";

  # Shared rei CLI runtime environment (connection string + keiro routing),
  # also consumed by home/mina.nix so mina's spawned `rei` reads current data.
  reiCli = import ./rei-cli-env.nix {
    inherit pkgs lib pgSocket;
    topicProfilesEnabled = config.workstation.reiMori.enable;
    apiTokenMapPath = age.secrets.rei-api-tokens.path;
    projectOutcomeWritesEnabled = config.workstation.reiMori.projectOutcomeWrites;
  };
  connStr = reiCli.connStr;
  kirokuMetricsPort = reiCli.kirokuMetricsPort;
  kirokuRemoteUrl = reiCli.kirokuRemoteUrl;
  topicProfileExports = lib.concatStringsSep "\n" (lib.mapAttrsToList
    (name: value: ''export ${name}="${value}"'') reiCli.topicProfileEnv);
  rei-cli-wrapper = pkgs.writeShellScriptBin "rei" ''
    set -euo pipefail
    ${topicProfileExports}
    ${reiCli.apiExports}

    if [ "$#" -ge 3 ] \
      && [ "$1" = "kiroku" ] \
      && { [ "$2" = "subscriptions" ] || [ "$2" = "subscription" ]; } \
      && [ "$3" = "status" ]; then
      shift 3

      format="table"
      remoteUrl="''${KIROKU_REMOTE_URL:-${kirokuRemoteUrl}}"

      while [ "$#" -gt 0 ]; do
        case "$1" in
          --format)
            format="$2"
            shift 2
            ;;
          --format=*)
            format="''${1#--format=}"
            shift
            ;;
          --remote-url)
            remoteUrl="$2"
            shift 2
            ;;
          --remote-url=*)
            remoteUrl="''${1#--remote-url=}"
            shift
            ;;
          -h|--help)
            exec ${reiBin} kiroku subscriptions status --help
            ;;
          *)
            exec ${reiBin} kiroku subscriptions status "$@"
            ;;
        esac
      done

      json="$(${pkgs.curl}/bin/curl -fsS "$remoteUrl/subscriptions")"
      case "$format" in
        json)
          printf '%s\n' "$json"
          ;;
        table)
          printf 'SUBSCRIPTION\tPHASE\tGLOBAL_POSITION\tMEMBER\n'
          printf '%s\n' "$json" \
            | ${pkgs.jq}/bin/jq -r '.[] | [.subscription, .phase, (.global_position | tostring), (.member | tostring)] | @tsv'
          ;;
        *)
          printf 'rei: invalid --format %s (expected table or json)\n' "$format" >&2
          exit 1
          ;;
      esac
      exit 0
    fi

    exec ${reiBin} "$@"
  '';
  otelEnv = serviceName: {
    OTEL_SDK_DISABLED = "false";
    OTEL_TRACES_EXPORTER = "otlp";
    OTEL_SERVICE_NAME = serviceName;
    # hs-opentelemetry's HTTP exporter appends /v1/traces to
    # OTEL_EXPORTER_OTLP_ENDPOINT. Point the base endpoint at VictoriaTraces'
    # OpenTelemetry insert prefix so the final request goes to
    # /insert/opentelemetry/v1/traces.
    OTEL_EXPORTER_OTLP_ENDPOINT = "http://localhost:10428/insert/opentelemetry";
    OTEL_EXPORTER_OTLP_PROTOCOL = "http/protobuf";
    REI_DEPLOYMENT_ENVIRONMENT = "local";
  };
  otelExports = serviceName:
    lib.concatStringsSep "\n" (lib.mapAttrsToList
      (name: value: ''
        export ${name}="${value}"
      '')
      (otelEnv serviceName));

  waitForPg = ''
    until ${pg}/bin/pg_isready -h "${pgSocket}" > /dev/null 2>&1; do
      sleep 2
    done
  '';

  rei-subscription-wrapper = pkgs.writeShellScript "rei-subscription" ''
    set -euo pipefail
    export REI_PG_CONNECTION_STRING="${connStr}"
    export PG_CONNECTION_STRING="${connStr}"
    ${otelExports "rei-subscription"}

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    ${waitForPg}

    exec ${reiBin} subscription run all
  '';

  # Scheduled Claude calls share the existing shell credential. Load it only
  # for the provider subprocess so the worker and other providers need no token.
  claudeWorkerCli = pkgs.writeShellScriptBin "claude" ''
    export PATH="${agentCliPath}"
    if [ -r "${age.secrets.claude-oauth-token.path}" ]; then
      export CLAUDE_CODE_OAUTH_TOKEN="$(< "${age.secrets.claude-oauth-token.path}")"
    fi
    exec claude "$@"
  '';

  rei-worker-wrapper = pkgs.writeShellScript "rei-worker" ''
    set -euo pipefail
    export REI_PG_CONNECTION_STRING="${connStr}"
    export PG_CONNECTION_STRING="${connStr}"
    ${otelExports "rei-worker"}

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    ${waitForPg}

    exec ${reiBin} worker all
  '';

  rei-worker-git-sync-wrapper = pkgs.writeShellScript "rei-worker-git-sync" ''
    set -euo pipefail
    export REI_PG_CONNECTION_STRING="${connStr}"
    export PG_CONNECTION_STRING="${connStr}"
    ${otelExports "rei-worker-git-sync"}

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    ${waitForPg}

    exec ${reiBin} worker git-sync
  '';

  # keiro migration: hosts the keiro reactive layer (inline+async projections, Routers,
  # process managers, durable timers, git side-effect legs) for every flipped context.
  # Replaces the message-db polling subscriber + the conflicting pgmq processors.
  rei-worker-kiroku-wrapper = pkgs.writeShellScript "rei-worker-kiroku" ''
    set -euo pipefail
    export REI_PG_CONNECTION_STRING="${connStr}"
    export PG_CONNECTION_STRING="${connStr}"
    export REI_KIROKU_METRICS_PORT="${kirokuMetricsPort}"
    ${otelExports "rei-worker-kiroku"}

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    ${waitForPg}

    exec ${reiBin} worker kiroku
  '';

  # rei's HTTP API (rei-api); where it listens is shared with the Caddy proxy.
  reiApi = import ./rei-api-env.nix;
  reiOps = import ./rei-ops-env.nix;
  reiApiPort = toString reiApi.port;
  reiApiTokensPath = age.secrets.rei-api-tokens.path;
  reiRecorderPath = age.secrets.mori-rei-app-recorder.path;
  moriApi = import ./mori-api-env.nix;

  rei-api-wrapper = pkgs.writeShellScript "rei-api" ''
    set -euo pipefail
    export REI_PG_CONNECTION_STRING="${connStr}"
    export PG_CONNECTION_STRING="${connStr}"
    export REI_API_PORT="${reiApiPort}"
    # Only `POST /api/v1/projects/commands/sync` reads Mori; without it the
    # server still starts and a sync answers 503 mori_unconfigured.
    export MORI_API_URL="${moriApi.url}"
    ${otelExports "rei-api"}

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    # Wait for agenix to decrypt the token map. launchd can start this agent
    # before /run/agenix is populated at login, and an empty REI_API_TOKENS
    # would boot a server that rejects every write.
    until [ -r "${reiApiTokensPath}" ] && [ -r "${reiRecorderPath}" ]; do
      sleep 2
    done
    REI_API_TOKENS="$(${pkgs.python3}/bin/python3 ${../bin/rei-api-credential.py} tokens "${reiApiTokensPath}" "${reiRecorderPath}")"
    export REI_API_TOKENS
    REI_API_CREDENTIAL_POLICIES="$(${pkgs.python3}/bin/python3 ${../bin/rei-api-credential.py} policies "${reiApiTokensPath}" "${reiRecorderPath}")"
    export REI_API_CREDENTIAL_POLICIES

    ${waitForPg}

    exec ${pkgs.rei-api}/bin/rei-api
  '';

  rei-ops-wrapper = pkgs.writeShellScript "rei-ops" ''
    set -euo pipefail
    export REI_PG_CONNECTION_STRING="${connStr}"
    ${waitForPg}
    exec ${reiBin} ops serve-http --bind 127.0.0.1 --port ${toString reiOps.port} \
      --allow-origin ${lib.escapeShellArg reiOps.origin}
  '';

  # Forced command for a client's remote `rei` (home/rei-mori-client.nix),
  # installed at a stable path for the owner's authorized_keys entry:
  #
  #   restrict,pty,command="/Users/shinzui/.local/libexec/rei-ssh-dispatch" ssh-ed25519 ...
  #
  # It carries the owner's own local settings and runs the managed Rei by
  # absolute path, so neither the login environment nor a client's
  # high-priority remote `rei` on PATH can redirect it to another machine.
  rei-ssh-dispatch = pkgs.writeShellScript "rei-ssh-dispatch" (
    if !config.workstation.reiMori.enable then ''
      echo "rei SSH client: this host does not run the Rei/Mori runtime; remote rei is refused." >&2
      exit 2
    '' else ''
      set -euo pipefail
      export REI_API_URL="${reiCli.cliEnv.REI_API_URL}"
      export REI_PG_CONNECTION_STRING="${connStr}"
      export PG_CONNECTION_STRING="${connStr}"
      export KIROKU_REMOTE_URL="${kirokuRemoteUrl}"
      export MORI_API_URL="${moriApi.url}"
      export PATH="${agentCliPath}"
      ${otelExports "rei"}
      export REI_SSH_DISPATCH_REI="${rei-cli-wrapper}/bin/rei"
      exec ${pkgs.python3}/bin/python3 ${../bin/rei-ssh-dispatch.py}
    '');

  rei-zsh-completions = pkgs.runCommand "rei-zsh-completions" { } ''
    REI_PG_CONNECTION_STRING="host=localhost dbname=rei" ${reiBin} completions zsh > $out
  '';

  rei-db-setup = pkgs.writeShellScriptBin "rei-db-setup" ''
    set -euo pipefail
    pg-ensure-db rei

    echo ""
    echo "Database ready! Next: run migrations from the rei dev shell:"
    echo "  cd ~/Keikaku/bokuno/rei-project/rei-production"
    echo "  PGHOST=${pgSocket} PGDATABASE=rei just run-migrations"
  '';
in
{
  home.packages = [
    rei-cli-wrapper
    (lib.meta.lowPrio pkgs.rei)
    rei-db-setup
  ];

  home.file.".zfunc/_rei".source = rei-zsh-completions;
  home.file.".local/libexec/rei-ssh-dispatch".source = rei-ssh-dispatch;

  home.activation.rei-log-dir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${reiLogDir}"
  '';

  # Stop rei agents and wait for processes to fully exit before home-manager
  # tries to re-register them. Without this, bootout returns before the process
  # terminates, and the subsequent bootstrap fails with I/O error (code 5).
  #
  # IMPORTANT: Only bootout if the plist actually changed. setupLaunchAgents
  # skips unchanged plists, so booting out unconditionally leaves them unloaded.
  home.activation.rei-stop-agents = lib.hm.dag.entryBefore [ "setupLaunchAgents" ] ''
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
        # NOTE: home-manager runs activation blocks under `set -euo pipefail`.
        # A loaded-but-not-running agent (e.g. one crash-looping in "spawn
        # scheduled", with no `pid = ` line) makes a `grep 'pid ='` exit 1,
        # which pipefail propagates and set -e turns into an aborted switch —
        # leaving the profile bumped but launchd plists + current-system stale.
        # Use awk alone (exits 0 on no match) and guard with `|| true`.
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

    stop_and_wait "com.shinzui.rei-worker"
    stop_and_wait "com.shinzui.rei-subscription"
    stop_and_wait "com.shinzui.rei-worker-git-sync"
    stop_and_wait "com.shinzui.rei-worker-kiroku"
    stop_and_wait "com.shinzui.rei-api"
    stop_and_wait "com.shinzui.rei-ops"
  '';

  programs.zsh.sessionVariables = {
    REI_API_URL = reiCli.cliEnv.REI_API_URL;
    REI_PG_CONNECTION_STRING = connStr;
    KIROKU_REMOTE_URL = kirokuRemoteUrl;
  } // reiCli.topicProfileEnv // otelEnv "rei";

  # keiro migration cutover (EP-24): the message-db polling subscriber is obsolete once
  # message-db is frozen — inline keiro projections keep read models current in-transaction.
  # Disabled (not deleted) so it can be re-enabled for a rollback. Re-home: rei worker kiroku.
  launchd.agents.rei-subscription = {
    enable = false;
    config = {
      Label = "com.shinzui.rei-subscription";
      ProgramArguments = [ "${rei-subscription-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 30;
      StandardOutPath = "${reiLogDir}/subscription.stdout.log";
      StandardErrorPath = "${reiLogDir}/subscription.stderr.log";
      EnvironmentVariables = {
        REI_PG_CONNECTION_STRING = connStr;
        PG_CONNECTION_STRING = connStr;
      } // reiCli.topicProfileEnv // otelEnv "rei-subscription";
    };
  };

  # pg-migrate cutover (Rei EP-170): the current `rei worker all` is Kiroku-aware and
  # owns the surviving PGMQ queues plus their 60-second scheduler. Run it beside the
  # Kiroku reactive-layer host so reflection, reminder, agent-schedule, agent-work, and
  # workspace Git jobs remain live after the cutover.
  launchd.agents.rei-worker = {
    enable = true;
    config = {
      Label = "com.shinzui.rei-worker";
      ProgramArguments = [ "${rei-worker-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      # Rei's default drain budget is 30 seconds; leave launchd enough time to report
      # a forced drain rather than terminating the process at the same boundary.
      ExitTimeOut = 45;
      StandardOutPath = "${reiLogDir}/worker.stdout.log";
      StandardErrorPath = "${reiLogDir}/worker.stderr.log";
      EnvironmentVariables = {
        REI_PG_CONNECTION_STRING = connStr;
        PG_CONNECTION_STRING = connStr;
        # Scheduled agent work launches the configured provider CLI by name.
        # launchd's default PATH cannot see the user-installed Claude CLI or
        # the Nix-installed Codex CLI.
        PATH = "${claudeWorkerCli}/bin:${agentCliPath}";
        REI_SHIBUYA_METRICS_PORT = toString reiOps.pgmqWorkerInspectionPort;
        REI_SHIBUYA_METRICS_ORIGIN = reiOps.origin;
      } // reiCli.topicProfileEnv // otelEnv "rei-worker";
    };
  };

  # Retained as a rollback option for deployments that intentionally host only the Git
  # side-effect queue. The consolidated worker above now owns workspace_git_sync too, so
  # running both would create redundant competing consumers.
  launchd.agents.rei-worker-git-sync = {
    enable = false;
    config = {
      Label = "com.shinzui.rei-worker-git-sync";
      ProgramArguments = [ "${rei-worker-git-sync-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 30;
      StandardOutPath = "${reiLogDir}/worker-git-sync.stdout.log";
      StandardErrorPath = "${reiLogDir}/worker-git-sync.stderr.log";
      EnvironmentVariables = {
        REI_PG_CONNECTION_STRING = connStr;
        PG_CONNECTION_STRING = connStr;
      } // reiCli.topicProfileEnv // otelEnv "rei-worker-git-sync";
    };
  };

  # keiro migration cutover (EP-24): the keiro reactive-layer host. Runs the
  # inline/async projections, Routers, process managers, durable timers (reminder
  # fire, dormancy daily-eval), and git side-effect legs. Every leg now runs
  # unconditionally -- the REI_KIROKU_CONTEXTS gate was retired on 2026-09-09.
  launchd.agents.rei-worker-kiroku = {
    enable = true;
    config = {
      Label = "com.shinzui.rei-worker-kiroku";
      ProgramArguments = [ "${rei-worker-kiroku-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 30;
      StandardOutPath = "${reiLogDir}/worker-kiroku.stdout.log";
      StandardErrorPath = "${reiLogDir}/worker-kiroku.stderr.log";
      EnvironmentVariables = {
        REI_PG_CONNECTION_STRING = connStr;
        PG_CONNECTION_STRING = connStr;
        REI_KIROKU_METRICS_PORT = kirokuMetricsPort;
        REI_SHIBUYA_METRICS_PORT = toString reiOps.workerInspectionPort;
        REI_SHIBUYA_METRICS_ORIGIN = reiOps.origin;
      } // reiCli.topicProfileEnv // otelEnv "rei-worker-kiroku";
    };
  };

  # rei's HTTP API (rei-api, ExecPlan 243's project endpoints). A thin adapter
  # over the same store the CLI and workers use: it never migrates, and its
  # asynchronously fed read models are kept current by rei-worker-kiroku above.
  # Health: GET http://127.0.0.1:8775/health/ready, or http://rei.localhost/health/ready
  # through home/local-web-proxy.nix (this machine only).
  launchd.agents.rei-api = {
    enable = true;
    config = {
      Label = "com.shinzui.rei-api";
      ProgramArguments = [ "${rei-api-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 30;
      StandardOutPath = "${reiLogDir}/api.stdout.log";
      StandardErrorPath = "${reiLogDir}/api.stderr.log";
      EnvironmentVariables = {
        REI_PG_CONNECTION_STRING = connStr;
        PG_CONNECTION_STRING = connStr;
        REI_API_PORT = reiApiPort;
        REI_IDENTITY_MODE = "personal";
        MORI_API_URL = moriApi.url;
      } // reiCli.topicProfileEnv // otelEnv "rei-api";
    };
  };

  launchd.agents.rei-ops = {
    enable = true;
    config = {
      Label = "com.shinzui.rei-ops";
      ProgramArguments = [ "${rei-ops-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 30;
      StandardOutPath = "${reiLogDir}/ops.stdout.log";
      StandardErrorPath = "${reiLogDir}/ops.stderr.log";
    };
  };
}
