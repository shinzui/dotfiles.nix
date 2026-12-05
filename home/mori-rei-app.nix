{ config, pkgs, lib, age, ... }:

let
  pg = config.services.postgresql.package;
  pgSocket = config.services.postgresql.socketDir;
  logDir = "${config.home.homeDirectory}/.mori-rei-app/logs";
  agentCliPath = "${config.home.homeDirectory}/.local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";
  # Separate operational database for mori-rei-app: owns the
  # public.webhook_delivery idempotency table. Kept out of the rei
  # event store so rei's schema is not coupled to application state.
  appConnStr = "host=${pgSocket} dbname=mori_rei_app";
  secretPath = age.secrets.mori-rei-app-webhook-secret.path;
  recorderPath = age.secrets.mori-rei-app-recorder.path;
  reiApiUrl = (import ./rei-api-env.nix).url;
  # Mori's HTTP API, used to resolve each commit's repoId to its project.
  # Unset, the app dials :8080 (Redpanda Console) and every commit group falls
  # back to the intention's local-repo property.
  moriApiUrl = (import ./mori-api-env.nix).url;

  mori-rei-app-wrapper = pkgs.writeShellScript "mori-rei-app" ''
    set -euo pipefail
    export REI_API_URL="${reiApiUrl}"
    export MORI_REI_APP_PG_CONNECTION_STRING="${appConnStr}"
    export MORI_API_URL="${moriApiUrl}"
    export PATH="${agentCliPath}"

    exec >  >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    # Wait for agenix to decrypt the webhook secret. launchd can start this
    # agent before /run/agenix is populated at login; reading early yields an
    # empty WEBHOOK_SECRET and silently breaks signature verification because
    # `export VAR=$(cat …)` hides cat's failure from `set -e`.
    until [ -r "${secretPath}" ] && [ -r "${recorderPath}" ]; do
      sleep 2
    done
    WEBHOOK_SECRET="$(cat ${secretPath})"
    export WEBHOOK_SECRET
    REI_API_TOKEN="$(${pkgs.python3}/bin/python3 ${../bin/rei-api-credential.py} recorder-token "${recorderPath}")"
    export REI_API_TOKEN

    # Wait for PostgreSQL to be ready
    until ${pg}/bin/pg_isready -h "${pgSocket}" > /dev/null 2>&1; do
      sleep 2
    done

    # Ensure the operational database exists (idempotent). createdb
    # exits non-zero if the database is already there, which is the
    # steady state after the first successful startup.
    ${pg}/bin/createdb -h "${pgSocket}" mori_rei_app 2>/dev/null || true

    exec ${pkgs.mori-rei-app}/bin/mori-rei-app serve
  '';
in
{
  home.packages = [
    pkgs.mori-rei-app
  ];

  home.activation.mori-rei-app-log-dir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${logDir}"
  '';

  programs.zsh.sessionVariables = {
    MORI_REI_APP_PG_CONNECTION_STRING = appConnStr;
  };

  # Stop mori-rei-app agent and wait for process to fully exit before
  # home-manager tries to re-register it.
  #
  # IMPORTANT: Only bootout if the plist actually changed. setupLaunchAgents
  # skips unchanged plists, so booting out unconditionally leaves them unloaded.
  home.activation.mori-rei-app-stop-agents = lib.hm.dag.entryBefore [ "setupLaunchAgents" ] ''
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

    stop_and_wait "com.shinzui.mori-rei-app"
  '';

  launchd.agents.mori-rei-app = {
    enable = true;
    config = {
      Label = "com.shinzui.mori-rei-app";
      ProgramArguments = [ "${mori-rei-app-wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 15;
      StandardOutPath = "${logDir}/server.stdout.log";
      StandardErrorPath = "${logDir}/server.stderr.log";
      EnvironmentVariables = {
        REI_API_URL = reiApiUrl;
        MORI_REI_APP_PG_CONNECTION_STRING = appConnStr;
        MORI_API_URL = moriApiUrl;
        # The summariser shells out to `claude`, which is user-installed
        # under ~/.local/bin and not on launchd's default PATH.
        PATH = agentCliPath;
      };
    };
  };
}
