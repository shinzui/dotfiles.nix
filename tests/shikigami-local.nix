{ pkgs, postgresql, socketDir, port, role }:

let
  upstream = pkgs.shikigami-local;
  makePackage = source: import ../home/shikigami-package.nix {
    inherit pkgs postgresql socketDir port role;
    upstream = source;
  };
  managed = makePackage upstream;

  # Use the real migrations with one injected verifier failure. The stand-in
  # records entry so the driver can detect a scheduler that reaches 'local up'.
  standIn = pkgs.writeShellScript "shikigami-test-command" ''
    case "$1 $2" in
      "db verify-schema")
        echo "injected verify-schema failure" >&2
        exit 42
        ;;
      "local up")
        touch "''${SHIKIGAMI_TEST_MARKER:?}"
        ;;
      *)
        exec ${upstream}/bin/shikigami "$@"
        ;;
    esac
  '';
  broken = makePackage (pkgs.runCommand "shikigami-test-upstream" { } ''
    mkdir -p "$out/bin"
    ln -s ${upstream}/share "$out/share"
    ln -s ${standIn} "$out/bin/shikigami"
  '');

  activationScript = package: pkgs.writeShellScript "shikigami-test-activation" ''
    set -euo pipefail
    # Model Home Manager's run dispatch in both modes using the same fragment.
    run() {
      if [[ -v DRY_RUN ]]; then
        printf 'would run %s\n' "$*"
      else
        "$@"
      fi
    }
    ${package.activation}
  '';
in
pkgs.runCommand "shikigami-local-test" { } ''
  mkdir "$out"
  ln -s ${managed}/bin "$out/bin"
  ln -s ${managed}/share "$out/share"
  ln -s ${managed} "$out/managed"
  ln -s ${managed.scheduler} "$out/start"
  ln -s ${activationScript managed} "$out/activate"
  ln -s ${activationScript broken} "$out/activate-broken"
  ln -s ${broken.scheduler} "$out/start-broken"
  ln -s ${broken} "$out/broken"
  ln -s ${postgresql}/bin "$out/postgresql"
  printf '%s\n' ${pkgs.lib.escapeShellArg managed.target} > "$out/target"
  printf '%s\n' ${upstream} ${postgresql} > "$out/inputs"
''
