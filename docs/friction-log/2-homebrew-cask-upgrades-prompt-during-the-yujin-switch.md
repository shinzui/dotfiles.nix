---
type: Friction Entry
title: "Homebrew cask upgrades prompt during the Yujin switch"
description: "The full dotfiles switch reached Homebrew cask upgrades before Shikigami activation and needed fresh administrator input."
generated:
  by: "codex-cli/gpt-6.2-sol"
  at: "2026-12-16T01:04:18Z"
frictionId: FRIC-2
status: "accepted"
impact: blocked
kind: environment
origin: "mori://shinzui/dotfiles.nix"
affects: "mori://shinzui/dotfiles.nix"
plan: "docs/plans/9-deploy-standalone-shikigami-through-dotfiles.md"
resolution: "Keep the existing Homebrew activation policy and temporarily defer unrelated package updates and upgrades in the user Brew environment during Shikigami qualification."
amended:
  - by: "codex-cli/gpt-6.2-sol"
    at: "2026-12-16T01:10:56Z"
    change: "Retry the interrupted activation with a temporary Brew environment so the switches can qualify Shikigami."
---
# Homebrew cask upgrades prompt during the Yujin switch

## Attempted

Build Yujin and run the documented privileged switch from the operator-authenticated Rex terminal.

## Encountered

The Darwin activation started Homebrew upgrades for Discord and Notion. The nested sudo prompt waited for another password before Home Manager activation.

```text
Homebrew printed Upgrading discord and Upgrading notion. The Discord cask subprocess waited in sudo -u root -E -- /bin/launchctl print user/501/com.discord.discord.ShipIt.
```
