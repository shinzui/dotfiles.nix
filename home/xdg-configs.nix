{ config, lib, ... }:

let
  inherit (config.lib.file) mkOutOfStoreSymlink;
  nixConfigDir = "${config.home.homeDirectory}/.config/dotfiles.nix";

  # Whole app config directories to symlink. Each name corresponds to a
  # directory under config/xdg/ that will be symlinked to ~/.config/<name>,
  # making home-manager the owner of everything under it.
  trackedConfigDirs = [
    "ghostty"
    "kazuha"
    "rei"
  ];

  # Individual files to symlink, for apps where only part of the config
  # directory is tracked. Each path is relative to config/xdg/ and lands at
  # ~/.config/<path>; the rest of the app's directory (e.g.
  # ~/.config/mina/agents) stays unmanaged.
  trackedConfigFiles = [
    "baikai/agents.kdl"
    "mina/config.kdl"
    "mori/config.dhall"
    "mori/agents"
    "nihongo/config.kdl"
    "okf/config.dhall"
    "seihou/config.dhall"
  ];
in
{
  xdg.configFile = lib.genAttrs (trackedConfigDirs ++ trackedConfigFiles) (path: {
    source = mkOutOfStoreSymlink "${nixConfigDir}/config/xdg/${path}";
  });
}
