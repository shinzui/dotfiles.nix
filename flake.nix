{
  description = "Shinzui's dotfiles";

  inputs = {
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    # Shared Haskell toolchain base flake. Every shinzui Haskell project below
    # follows this single input (and its pinned nixpkgs), so they all build
    # against one GHC 9.12.4 toolchain and one nixpkgs revision — maximizing
    # binary-cache sharing across the projects and avoiding toolchain rebuilds
    # when nixpkgs-unstable moves.
    haskell-nix-dev.url = "github:shinzui/haskell-nix-dev";

    darwin = {
      url = "github:LnL7/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs-unstable";
    };
    # Consumed by default.nix (legacy non-flake entry point), which reads its
    # rev straight out of flake.lock — not referenced from flake.nix itself.
    flake-compat = { url = "github:edolstra/flake-compat"; flake = false; };
    nix-neovimplugins = { url = "github:NixNeovim/NixNeovimPlugins"; };
    vim-rescript = { url = "github:rescript-lang/vim-rescript"; flake = false; };
    keiro-syntax = { url = "github:shinzui/keiro-syntax"; flake = false; };
    private-fonts = { url = "git+ssh://git@github.com/shinzui/fonts"; };
    dotfiles-private = {
      url = "git+ssh://git@github.com/shinzui/dotfiles-private.nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    bun2nix = {
      url = "github:nix-community/bun2nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # A home-manager module running a local Redpanda cluster on Apple Container.
    # Not a Haskell project, so it follows nixpkgs-unstable rather than the
    # shared Haskell toolchain flake the tools below use.
    redpanda-container = {
      url = "github:shinzui/redpanda-container";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # Organization sources use SSH because personal fine-grained tokens are
    # limited to their resource owner. Keep these existing source revisions;
    # review the overrides when updating the consuming tool inputs.
    mori = {
      # Tracks master. A revision that adds migrations or changes the projection
      # catalog must be applied to the global registry (stopped writers, backup,
      # mori-migrations up, `mori ops rebuild adopt`) before activation; the
      # services refuse to start against an unmigrated or drifted registry.
      # Runbook: mori://shinzui/mori docs/operations/backup-restore.md (artifact-level URI pending)
      url = "github:shinzui/mori";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    rei = {
      # mori://shinzui/rei/masterplans/34-upgrade-rei-to-released-keiro-and-connect-its-dsl-topology-to-keiro-ui
      url = "github:shinzui/rei/d4606665bae13971f271d79c9bbafc959196a7ef";
    };
    reiko = {
      url = "github:shinzui/reiko";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    seihou = {
      url = "github:shinzui/seihou";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    kizamu = {
      url = "github:shinzui/kizamu";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    kazuha = {
      url = "github:shinzui/kazuha";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    mori-ui = {
      # A bun application with its own pinned nixpkgs and bun2nix; built as-is.
      # The service is home/mori-ui.nix.
      url = "github:shinzui/mori-ui";
    };
    keiro-ui.url = "github:shinzui/keiro-ui/256528be2441d1f3de1651cc0c2d69836e045941";
    mina = {
      url = "github:shinzui/mina";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    nihongo = {
      url = "github:shinzui/nihongo";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    shiki = {
      url = "github:shinzui/shiki";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    # Keep the toolchain of the qualified standalone package.
    shikigami.url = "github:shinzui/shikigami/8e00c6834938d6faee641fdb17191fc0a1468895";
    # The Hanmoto CLI (mori://shinzui/hanmoto). No follows: the flake rev-pins its
    # own haskell-nix-dev and Keiro runtime selection, so it builds the same
    # closure as the project's dev shell and the cachix-warmed dependencies.
    hanmoto.url = "github:shinzui/hanmoto";
    okf = {
      url = "github:shinzui/okf";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    notion-cli = {
      url = "github:shinzui/notion-cli";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    mori-rei-app = {
      url = "github:shinzui/mori-rei-app/bca7f8bf7d5a07af870f1194adc81bf49b48bb08";
      # The HTTP client uses its own qualified source and package cohort.
    };
    mori-kaizen-src.url = "github:shinzui/mori-kaizen/ffac8aa228b16ceb52814f4bd539192064e0490b";
    mori-kaizen-mori-src = {
      url = "github:shinzui/mori/9fb14656f6e53226d5f8bd1bdc2b43ae9e3fae80";
      flake = false;
    };
    mori-kaizen-app-src = {
      url = "github:shinzui/mori-app/e77fc97871bb895d6b8b6f323808f957844e4eef";
      flake = false;
    };
    notion-hub = {
      url = "github:shinzui/notion-hub";
      inputs.tan-effectful-src.url = "git+ssh://git@github.com/topagentnetwork/tan-effectful?rev=5e081ad8019b4731d1da37003c80aaaac6ccb5b5";
      inputs.typeid-hs-src.url = "git+ssh://git@github.com/topagentnetwork/typeid-hs?rev=e59e3f29237dcaddfd1faba158302532daf62a2a";
      inputs.nixpkgs.follows = "haskell-nix-dev/nixpkgs";
      inputs.haskell-nix-dev.follows = "haskell-nix-dev";
    };
    determinate = {
      url = "https://flakehub.com/f/DeterminateSystems/determinate/3";
    };
  };

  outputs = inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "aarch64-darwin" "aarch64-linux" "x86_64-linux" ];

      imports = [
        ./flake-modules/overlays.nix
        ./flake-modules/modules.nix
        ./flake-modules/darwin-configurations.nix
        ./flake-modules/packages.nix
      ];
    };
}
# vim: foldmethod=marker
