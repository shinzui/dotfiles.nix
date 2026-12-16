---
type: Friction Entry
title: "Homebrew cask upgrades prompt during the Yujin switch"
description: "The full dotfiles switch reached Homebrew cask upgrades before Shikigami activation and needed fresh administrator input."
generated:
  by: "codex-cli/gpt-6.2-sol"
  at: "2026-12-16T01:04:18Z"
frictionId: FRIC-2
status: "resolved"
impact: blocked
kind: environment
origin: "mori://shinzui/dotfiles.nix"
affects: "mori://shinzui/dotfiles.nix"
plan: "docs/plans/9-deploy-standalone-shikigami-through-dotfiles.md"
workaround: "Temporarily defer Homebrew metadata refreshes and package upgrades in the user Brew environment during Shikigami qualification."
resolution: "Disable Homebrew metadata refreshes and package upgrades during full workstation switches. Run upgrades explicitly in an interactive terminal."
amended:
  - by: "codex-cli/gpt-6.2-sol"
    at: "2026-12-16T01:10:56Z"
    change: "Retry the interrupted activation with a temporary Brew environment so the switches can qualify Shikigami."
  - by: "codex-cli/gpt-6"
    at: "2026-12-16T03:04:14Z"
    change: "Move Homebrew metadata refreshes and package upgrades out of routine switches on both workstations."
---
# Homebrew cask upgrades prompt during the Yujin switch

## Attempted

Build Yujin and run the documented privileged switch from the operator-authenticated Rex terminal.

## Encountered

The Darwin activation started Homebrew upgrades for Discord and Notion. The nested sudo prompt waited for another password before Home Manager activation.

```text
Homebrew printed Upgrading discord and Upgrading notion. The Discord cask subprocess waited in sudo -u root -E -- /bin/launchctl print user/501/com.discord.discord.ShipIt.
```

## Resolution

The [shared Homebrew configuration](../../darwin/homebrew.nix) passes
`HOMEBREW_NO_AUTO_UPDATE=1` and `--no-upgrade` during activation on both full
workstations. Bundle still installs missing declarations and applies cleanup.
The [maintenance command](../../README.md#everyday-commands) runs upgrades from
an interactive terminal where the operator can respond to cask prompts.

Configuration evaluation verified both flags on Yujin and Sungkyung. Live
verification of the new policy on Yujin is pending.
