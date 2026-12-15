# Standalone Shikigami on Yujin

Yujin installs `shikigami-local`, `shikigami-agent-run`,
`shikigami-agent-launch`, `shikigami-migrate` and `shikigami-init`. The
managed commands use the workstation PostgreSQL Unix socket and the
`shikigami_local` database. Routines use the local-operator trust tier, and
the default model provider uses the current user's Claude Code login.

## Install or repair

Use the owner build and administrator switch from the dotfiles checkout.

```bash
./bin/build.sh yujin && sudo ./bin/darwin-rebuild.sh yujin
```

Activation waits for PostgreSQL, creates the database if needed, and runs
`shikigami-migrate up`, `verify` and `verify-schema`. To retry database setup
after fixing an error, run `shikigami-init`. If activation failed with
scheduling enabled, repeat the build and switch after repair so launchd gets
a fresh readiness file.

Before adopting an existing database, confirm that `shinzui` owns it and
inspect `shikigami-migrate status` with the built profile. Before upgrading
to a revision with a changed migration plan, back up the database and prove
restore on a disposable cluster. Keep the database and runtime state when
rolling back a dotfiles generation. Keep profile generations containing
schemas imported by active declarations.

## Run and inspect a routine

From the target Git checkout, create a routine and edit its Skill under
`${XDG_CONFIG_HOME:-$HOME/.config}/shikigami/agents/skills/repo-digest/SKILL.md` to
describe the desired report. Review the displayed repository and permissions
before confirming the grant.

```bash
shikigami-local new repo-digest
shikigami-local grant repo-digest --in "$PWD"
shikigami-local doctor --workspace "$PWD"
shikigami-local run repo-digest --no-confirm
shikigami-local runs
```

Use the workflow ID from `runs` with `shikigami-local ledger --run "$run_id"`.
Reports and approval requests live under
`${XDG_STATE_HOME:-$HOME/.local/state}/shikigami`. If a run pauses, keep its
declaration, database and state directory available. Confirm the prompt
describes the intended output, resolve the review ID once, then resume the
workflow with the same declaration and approval settings.

```bash
shikigami-local approvals pending
shikigami-local approvals resolve "$review_id"
shikigami-agent-run --agent "$declaration" --resume "$run_id" --no-confirm \
  --set approval.require_outputs=local.report
```

The upstream guides describe routine declarations and the local trust model.
See `mori://shinzui/shikigami/okf/user/concepts/DOC-24` and
`mori://shinzui/shikigami/okf/user/concepts/DOC-21`.

## Schedule routines

Create a routine with `shikigami-local new scheduled-digest --every '0 9 * * *'`,
write its Skill, and grant it from the intended checkout. Set
`workstation.shikigami.scheduler.enable = true;` in `hosts/yujin/home.nix` and
repeat the build and switch. The per-user launchd job waits for verified
activation and checks the database again at startup.

```bash
job="gui/$(id -u)/com.shinzui.shikigami-local"
launchctl print "$job"
logs="${XDG_STATE_HOME:-$HOME/.local/state}/shikigami/logs"
tail -n 30 "$logs/scheduler.log" "$logs/scheduler.err"
```

The scheduler reads declarations and stored grants at startup. After changing
a declaration or its schedule, grant the new declaration and restart the job
between runs with `launchctl kickstart -k "$job"`. When no routine has a current
grant, the scheduler exits successfully and stays idle until the next explicit
start or login. Use `shikigami-local approvals` to list grants and
`shikigami-local revoke "$digest"` to revoke one.

To disable the scheduler, remove its enablement in `hosts/yujin/home.nix` and
repeat the build and switch. Check that `launchctl print "$job"` reports the job
absent.

## Qualification

See [ExecPlan 9](plans/9-deploy-standalone-shikigami-through-dotfiles.md) for the
acceptance procedure and current milestone status. The implementation commit
is `8d9e708`. The pinned Shikigami
revision is `d114ca57bee9c7fa50204d8fd5e35a88fc1bffc2`. The initial Yujin build
used macOS 27.2.1 (26B131), PostgreSQL 18.7 and Claude Code 2.1.348.

- The Yujin profile exposed all four upstream commands, found its installed
  schema from a fresh Git checkout and passed `--check-config` and migration
  plan inspection. Sungkyung has no managed package.
- On a disposable PostgreSQL 18 cluster, dry activation left the catalog empty.
  The real activation applied 129 migrations and its repeat recognized all
  129. Both verification checks passed in the presence of conflicting shell
  settings. An injected schema verifier failure kept the scheduler out of
  `up`.
- Disposable workflow `8aaca178-a7be-5e9e-9a65-8e7a6e166a52` kept its pending
  report approval across a restart of its own database. Resolution and resume
  delivered one report, preserved the single trial commit and reused the
  existing model work. The read-only trial used Claude Code to read the seeded
  README and quoted it in its report.

- A disposable launchd job ran the granted routine, skipped its changed schedule,
  and resumed scheduling after a fresh grant. Revoking the fixture grants left
  the job idle with exit code zero. The trial job was removed.
- Yujin's privileged switch, installed workflow and scheduler enable/disable
  qualification are pending administrator authentication. Scheduling defaults
  to disabled.
