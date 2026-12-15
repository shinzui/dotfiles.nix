---
type: Friction Entry
title: "Live dotfiles switch requires an interactive administrator"
description: "The Yujin sudo policy requires an administrator at the terminal before an agent can activate the reviewed generation."
generated:
  by: "codex-cli/gpt-6.2-sol"
  at: "2026-12-15T23:07:56Z"
frictionId: FRIC-1
status: "accepted"
impact: blocked
kind: environment
origin: "mori://shinzui/dotfiles.nix"
affects: "mori://shinzui/dotfiles.nix"
plan: "docs/plans/9-deploy-standalone-shikigami-through-dotfiles.md"
workaround: "Open a Rex terminal at sudo -v for the operator and verify database recovery in the disposable trial while waiting."
resolution: "Keep the existing Yujin sudo policy and perform the privileged switch from an operator-authenticated terminal."
amended:
  - by: "codex-cli/gpt-6.2-sol"
    at: "2026-12-15T23:10:15Z"
    change: "Treat administrator authentication as part of live workstation activation."
---
# Live dotfiles switch requires an interactive administrator

## Attempted

Check privileged switch availability on Yujin with sudo -n true before the deployment.

## Encountered

sudo required a password and the agent could not perform the live switch from its shell.

```text
sudo: a password is required
```

## Workaround

Open a Rex terminal at sudo -v for the operator and verify database recovery in the disposable trial while waiting.
