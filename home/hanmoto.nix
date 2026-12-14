{ pkgs, ... }:

# The Hanmoto publication CLI. Its server profiles live in dotfiles-private.nix
# (config/xdg/hanmoto/config.yaml); sign-in tokens stay in the macOS Keychain.
let
  hanmoto-zsh-completions = pkgs.runCommand "hanmoto-zsh-completions" { } ''
    ${pkgs.hanmoto}/bin/hanmoto --zsh-completion-script ${pkgs.hanmoto}/bin/hanmoto > $out
  '';
in
{
  home.packages = [
    pkgs.hanmoto
  ];

  home.file.".zfunc/_hanmoto".source = hanmoto-zsh-completions;
}
