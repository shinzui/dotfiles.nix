{ config, pkgs, lib, age, ... }:

let
  pg = config.services.postgresql.package;
  pgSocket = config.services.postgresql.socketDir;
  dbName = "mori_kaizen";
  dbUrl = "host=${pgSocket} dbname=${dbName}";
  moriApiUrl = (import ./mori-api-env.nix).url;
  label = "com.shinzui.mori-kaizen";
  logDir = "${config.home.homeDirectory}/.mori-kaizen/logs";
  secretPath = age.secrets.mori-kaizen-webhook-secret.path;

  wrapper = pkgs.writeShellScript "mori-kaizen-serve" ''
    set -euo pipefail
    exec > >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z')
    exec 2> >(${pkgs.moreutils}/bin/ts '%Y-%m-%dT%H:%M:%S%z' >&2)

    until [ -r "${secretPath}" ] && [ -s "${secretPath}" ] &&
      ${pg}/bin/pg_isready -h "${pgSocket}" >/dev/null 2>&1; do
      sleep 2
    done
    WEBHOOK_SECRET="$(cat "${secretPath}")"
    export WEBHOOK_SECRET

    dbExists="$(${pg}/bin/psql -XAt -v ON_ERROR_STOP=1 -h "${pgSocket}" -d postgres \
      -c "SELECT 1 FROM pg_database WHERE datname = '${dbName}'")"
    if [ "$dbExists" != 1 ]; then
      ${pg}/bin/createdb -h "${pgSocket}" "${dbName}"
    fi

    ${pkgs.mori-kaizen}/bin/mori-kaizen migrate
    exec ${pkgs.mori-kaizen}/bin/mori-kaizen serve
  '';
in
{
  home.packages = [ pkgs.mori-kaizen ];
  programs.zsh.sessionVariables = {
    MORI_KAIZEN_DATABASE_URL = dbUrl;
  };

  home.activation.mori-kaizen-log-dir = lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ] ''
    run mkdir -p "${logDir}"
  '';

  home.activation.mori-kaizen-stop-agents = lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ] ''
    stop_kaizen() {
      local target="gui/$(id -u)/${label}"
      local plist="LaunchAgents/${label}.plist"
      if cmp -s "$newGenPath/$plist" "$HOME/Library/$plist"; then
        return
      fi
      if /bin/launchctl print "$target" >/dev/null 2>&1; then
        local pid
        pid=$(/bin/launchctl print "$target" 2>/dev/null \
          | /usr/bin/awk '/[[:space:]]pid = /{print $NF; exit}') || true
        run /bin/launchctl bootout "$target"
        while [ -z "''${DRY_RUN:-}" ] && [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; do
          sleep 1
        done
      fi
    }
    stop_kaizen
  '';

  launchd.agents.mori-kaizen = {
    enable = config.workstation.reiMori.enable && config.workstation.reiMori.stage == "active";
    config = {
      Label = label;
      ProgramArguments = [ "${wrapper}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ExitTimeOut = 15;
      StandardOutPath = "${logDir}/server.stdout.log";
      StandardErrorPath = "${logDir}/server.stderr.log";
      EnvironmentVariables = {
        MORI_API_URL = moriApiUrl;
        MORI_KAIZEN_DATABASE_URL = dbUrl;
        PORT = "26863";
      };
    };
  };
}
