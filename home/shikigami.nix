{ config, pkgs, lib, ... }:

let
  cfg = config.workstation.shikigami;
  package = import ./shikigami-package.nix {
    inherit pkgs;
    upstream = pkgs.shikigami-local;
    postgresql = config.services.postgresql.package;
    socketDir = config.services.postgresql.socketDir;
    port = 5432;
    role = config.home.username;
  };

  label = "com.shinzui.shikigami-local";
  logDir = "${config.xdg.stateHome}/shikigami/logs";
  gate = "${logDir}/scheduler-ready";
  plist = "LaunchAgents/${label}.plist";
  activation = lib.hm.dag;
  quote = lib.escapeShellArg;
in
{
  options.workstation.shikigami = {
    enable = lib.mkEnableOption "the standalone Shikigami operator tools";
    scheduler.enable = lib.mkEnableOption "the standalone Shikigami routine scheduler";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    home.activation.shikigami-prepare = activation.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ] ''
      stop_shikigami() {
        local target="gui/$(id -u)/${label}"
        local job pid
        if job=$(/bin/launchctl print "$target" 2>/dev/null); then
          pid=$(/usr/bin/awk '/^[[:space:]]*pid = /{print $NF; exit}' <<< "$job")
          run /bin/launchctl bootout "$target"
          while [[ -z "''${DRY_RUN:-}" && -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; do
            sleep 1
          done
        fi
      }

      run /bin/rm -f ${quote gate}
      ${lib.optionalString cfg.scheduler.enable ''
        run /usr/bin/install -d -m 700 ${quote logDir}
      ''}
      if ! cmp -s "$newGenPath/${plist}" "$HOME/Library/${plist}"; then
        stop_shikigami
      fi
    '';

    home.activation.shikigami-init = activation.entryAfter [ "setupLaunchAgents" "shikigami-prepare" ] ''
      if ${package.activation}; then
        ${lib.optionalString cfg.scheduler.enable ''
          publish_shikigami_gate() (
            set -e
            umask 077
            local temp
            temp=$(/usr/bin/mktemp ${quote "${gate}.XXXXXXXX"})
            trap '/bin/rm -f "$temp"' EXIT
            printf '%s\n' ${quote "${package}"} > "$temp"
            /bin/mv -f "$temp" ${quote gate}
          )
          run publish_shikigami_gate
          shikigami_domain="gui/$(id -u)"
          if ! /bin/launchctl print "$shikigami_domain/${label}" >/dev/null 2>&1; then
            run /bin/launchctl bootstrap "$shikigami_domain" "$HOME/Library/${plist}"
          fi
        ''}
        :
      else
        shikigami_status=$?
        stop_shikigami
        exit "$shikigami_status"
      fi
    '';

    launchd.agents.shikigami-local = {
      enable = cfg.scheduler.enable;
      config = {
        Label = label;
        ProgramArguments = [ "${package.scheduler}" "${package}" gate ];
        RunAtLoad = true;
        KeepAlive.SuccessfulExit = false;
        ThrottleInterval = 15;
        ExitTimeOut = 15;
        StandardOutPath = "${logDir}/scheduler.log";
        StandardErrorPath = "${logDir}/scheduler.err";
        EnvironmentVariables = {
          HOME = config.home.homeDirectory;
          USER = config.home.username;
          LOGNAME = config.home.username;
          XDG_CONFIG_HOME = config.xdg.configHome;
          XDG_STATE_HOME = config.xdg.stateHome;
          PATH = lib.makeBinPath [ package pkgs.git ] + ":${config.home.homeDirectory}/.local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        };
      };
    };
  };
}
