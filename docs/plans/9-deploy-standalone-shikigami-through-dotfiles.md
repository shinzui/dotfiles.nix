---
id: 9
slug: deploy-standalone-shikigami-through-dotfiles
title: "Deploy standalone Shikigami through dotfiles"
kind: exec-plan
created_at: 2026-12-15T22:10:50Z
provenance:
  created_by:
    model: "gpt-6.2-sol"
    harness: "codex-cli"
    at: 2026-12-15T22:10:50Z
  reviews:
    - model: "gpt-6.3-astra"
      harness: "codex-cli"
      at: 2026-12-15T22:54:03Z
      verdict: "changes-requested"
      note: "M2–M4 need a disposable database target, a restart against the pending run's own database, and scheduler startup gated on verified setup."
  revisions:
    - model: "gpt-6.3-astra"
      harness: "codex-cli"
      at: 2026-12-15T22:54:55Z
      mode: "update"
      note: "Separate host and disposable checks, specify wrapper targets and approval evidence, and gate launchd on verified migrations."
    - model: "gpt-6.2-sol"
      harness: "codex-cli"
      at: 2026-12-15T23:04:07Z
      mode: "implement"
      note: "Implement pinned standalone CLI, database activation, and opt-in scheduler with disposable checks"
---

# Deploy standalone Shikigami through dotfiles

This is a living ExecPlan. Keep its progress, discoveries, decisions and outcomes current as implementation proceeds.

## Purpose / Big Picture

After a Yujin dotfiles switch, Shikigami should work from an ordinary Git checkout using the existing workstation PostgreSQL service and the operator's Claude Code login. A fresh installation should provision and migrate its database. The operator can create a routine, grant it access, see its report and action record, and recover a coding run paused for approval. A separately enabled launchd job can run granted routines on a schedule.

[Plan 4](4-bootstrap-persistent-shikigami-agents-and-validate-service-migration-learning.md) owns the persistent HTTP server, worker and Danwa migration workload. This plan owns the standalone local-operator workflow on Yujin.

## Progress

- [x] M1 (2026-12-15). Built the full Yujin system and user profile at Shikigami `d114ca5`. The four commands reported the pin, a fresh checkout scaffold imported the installed schema, and configuration and migration-plan checks passed. Sungkyung evaluated with the option disabled and no managed package.
- [x] M2 (2026-12-15). The disposable activation left the catalog empty in dry-run mode, applied 129 migrations with conflicting environment variables, reported all 129 as already applied on rerun, passed both verifiers and failed as expected with the cluster stopped or the verifier injected to fail.
- [x] M3 (2026-12-15). Switched Yujin with scheduling disabled and verified all five installed commands from a fresh login shell. The installed digest and the two independent approval-recovery workflows passed. Only the disposable trial's PostgreSQL server was restarted.
- [x] M4 (2026-12-15). The disposable gate rejected a failing verifier. The installed launchd job delivered a scheduled report, skipped a changed schedule until re-granted, and stayed idle after all fixture grants were revoked. Switching back removed the job and plist.

## Surprises & Discoveries

- The initial dotfiles build exposed the four commands and bundled schema. That generation was never activated. Its `--check-config` reported that no source supplied `database.connection_string`.
- Yujin's PostgreSQL launch agent disables TCP listening. The shared module exposes its PostgreSQL package and Unix socket directory, and its `pg-ensure-db` helper already waits for the database server and creates a named database. A read-only inventory during planning found neither `shikigami_local` nor `shikigami` on that socket.
- The packaged runtime and migrator read different database variables. The local CLI uses `PG_CONNECTION_STRING` and the migrator uses `DATABASE_URL`. Both can take a libpq connection string pointing at the same local socket database.
- The upstream macOS trial proved the installed Claude Code bridge and approval recovery against a disposable database. The successful live trial retained the operator's normal `HOME`, `USER` and `LOGNAME`. A launchd job needs its own environment because it does not source the operator's shell configuration.
- The review found that `pg-ensure-db` embeds its socket directory and leaves the port to the client. A shell override cannot redirect the generated wrappers reliably. On 2026-12-15 a read-only check on the workstation socket returned role `shinzui`, port 5432, PostgreSQL 18.7 and no `shikigami_local` database.
- The pinned migrator's `plan` reads the embedded plan without connecting. The runtime's `--check-config` validates settings without running the command. Use a live verification and a recorded run to prove routing.
- The administrator switch requires interactive authentication on Yujin ([FRIC-1](../friction-log/1-live-dotfiles-switch-requires-an-interactive-administrator.md)). The prepared profile and disposable trials can be checked in advance.
- Homebrew cask upgrades prompted for nested administrator authentication before Home Manager activation ([FRIC-2](../friction-log/2-homebrew-cask-upgrades-prompt-during-the-yujin-switch.md)). The qualification switches temporarily deferred unrelated Homebrew updates and upgrades using Homebrew's user environment file.
- The first scheduler-disable switch reached a loaded job and found that Home Manager's activation PATH does not expose `awk`. The stop hook now invokes `/usr/bin/awk` to inspect the job before unloading it. The retry removed the job and plist.

## Decision Log

- Roll out the shared Home Manager module on Yujin first. Keep its enablement in `hosts/yujin/home.nix` and keep routine supervision opt-in. This follows the workstation host-override convention and lets the operator grant a routine before enabling its schedule.
- Use `shikigami_local` in the host's PostgreSQL cluster. Treat that database as Shikigami's durable state. Use one resolved connection string for the runtime, migrations and supervisor. Keep generic database variables scoped to the processes that consume them.
- Give the managed commands the local-operator trust tier and default to the operator's existing Claude Code login. Keep grants, approval receipts, reports, local agent declarations and vendor authentication in the user's runtime state or configuration. Keep generated Nix settings free of credentials and starter repository grants.
- On 2026-12-15, separate the installed trial from a second build of the same wrappers bound to a disposable socket. Restart only the server holding that trial's pending run. This preserves the fixed workstation target and avoids interrupting other applications.
- On 2026-12-15, gate scheduler startup on successful installation. Home Manager can load the job during `setupLaunchAgents`, before the database activation step runs.

## Outcomes & Retrospective

The package, activation and opt-in launchd definitions are implemented. The
disposable live trial passed doctor, used Claude Code 2.1.348 to read and report
on the fixture, and recovered workflow `8aaca178-a7be-5e9e-9a65-8e7a6e166a52`.
The same review stayed pending after restarting the disposable PostgreSQL
18.7 cluster on port 55432. A new process resolved it once and another resumed
it. The branch stayed at its single commit, no additional model session ran,
and the ledger gained one report delivery.

The disposable test also verified that a missing scheduler gate or injected
schema-verification failure prevents entry to `shikigami-local up`. The
opt-in Home Manager generation built and its plist passed `plutil -lint`.
A temporary launchd job used that plist's lifecycle settings with the
disposable package and private trial directories. It delivered scheduled
workflow `f2c1cbfb-c1c8-5e62-b795-69a5dd22c175`, skipped the changed schedule
through a due minute, and delivered workflow
`8ccb4334-6a00-5a1d-be1c-e2d35cc79140` at 23:10 UTC after a fresh grant.
After revocation the job exited zero, stayed idle through its restart
interval, and was removed. The disposable PostgreSQL cluster was stopped.

Yujin switched from dotfiles revision `baa339905a5e91abd88f1946e01e8d3918e399d0`
with the scheduler disabled. Activation created `shikigami_local` owned by
`shinzui` and applied 129 migrations. The installed repair command reported
all 129 already applied and both verifications passed while its environment
pointed at a conflicting database. Doctor loaded the granted declaration and
the installed CLI delivered digest `60a4d835-bf7b-5347-8726-ff5e7fa72bad`.
Installed workflow `8e224ab5-704a-5eda-8aac-307e9233b7fd` delivered one
report after approval and resume. The branch kept its original commit and
the ledger recorded no additional model session or mutation. The shared
PostgreSQL process stayed up throughout.

The installed launchd job delivered scheduled workflow
`71dc5aef-79db-5532-bc1a-668e2b451392` at 01:10 UTC on December 16. After
the cron edit it logged the missing approval and exited zero. A full
two-minute cycle produced no report or relaunch. Re-granting delivered
workflow `e68013ce-e273-5604-95fd-c90bea5195af` at 01:14 UTC. Both reports
used Claude Code and recorded a permitted workspace read. With the fixture
grants revoked, the job exited zero and stayed idle past the restart delay.
The final switch removed the job and plist. No further report appeared
through the next due time. Migration and schema verification still passed,
and the shared PostgreSQL process retained its original PID.

FRIC-1 was accepted. The switch used operator authentication in Rex.
FRIC-2 was accepted. Unrelated Homebrew upgrades were deferred during the
qualification switches, and the temporary Homebrew environment was removed.

## Context and Orientation

Nix-darwin builds and switches each Mac's configuration. Home Manager installs user tools, settings and per-user launchd jobs. `flake-modules/darwin-configurations.nix` composes the full hosts. `home/default.nix` imports shared user modules and `hosts/yujin/home.nix` opts into host features. The workstation bootstrap keeps credentials and mutable identity outside public Nix configuration. [Shared workstation modules ADR](../adr/1-shared-workstation-modules-and-host-overrides.md) · [Private workstation bootstrap ADR](../adr/2-selective-private-workstation-bootstrap.md)

Use `home/postgresql.nix` as the owner of the local PostgreSQL service. It runs `com.shinzui.postgresql`, publishes `services.postgresql.package` and `services.postgresql.socketDir`, and installs `pg18` and `pg-ensure-db`. `home/mori-kaizen.nix` shows a service using that socket to wait, create its own database and migrate before serving. `home/mori-rei-app.nix` shows how existing launchd services supply a login tool path and application-specific environment explicitly. `bin/build.sh` and `bin/darwin-rebuild.sh` are the supported owner-build and administrator-switch commands. They share the host-specific input overrides in `.local-inputs/yujin` when present.

A routine consists of a Dhall declaration (a typed configuration file describing the task, permissions and schedule) and a Skill (instructions in `SKILL.md`). A grant records consent for that declaration and repository. A pending approval asks the operator to authorize one output of an already running workflow. The review ID identifies that request and the workflow ID identifies the run to resume. The local-operator trust tier enforces these grants on the user's machine. The model uses a per-run Model Context Protocol (MCP) bridge to request tools whose decisions appear in the ledger.

The first immutable standalone package qualified on arm64 macOS was `d114ca57bee9c7fa50204d8fd5e35a88fc1bffc2`. It exports `packages.aarch64-darwin.shikigami-local` with `shikigami-local`, `shikigami-agent-run`, `shikigami-agent-launch`, `shikigami-migrate` and the Dhall schema. The later qualification record at `mori://shinzui/shikigami/plans/31-deployable-service-stack-process-compose-packaging-and-configuration` corrects the install check to use `plan` and documents the trial of this exact package. See `mori://shinzui/shikigami/plans/144-run-claude-code-and-codex-as-governed-skill-model-providers-through-a-per-run-mcp-bridge` for live bridge qualification. If Mori resolves only `mori://shinzui/shikigami`, open the corresponding `docs/plans/<slug>.md` under that root using the full final URI segment. The operator guides resolve as `mori://shinzui/shikigami/okf/user/concepts/DOC-24` and `mori://shinzui/shikigami/okf/user/concepts/DOC-21`.

In `mori://shinzui/shikigami`, the roles share one frozen set of Cabal dependencies, migrations read their own configuration, and the local vendor CLI calls tools through the governed bridge. See project-relative `docs/adr/0039-deployment-roles-share-a-frozen-cabal-source-closure.md`, `docs/adr/0032-the-migration-cli-keeps-a-dedicated-configuration-boundary.md` and `docs/adr/0140-cli-sessions-are-turn-mapped-model-providers-behind-a-per-run-mcp-bridge.md`. These are plain Markdown decisions with artifact-level references pending. The workstation rollout decision is recorded in [Keep standalone Shikigami state on the workstation](../adr/3-keep-standalone-shikigami-on-the-workstation.md).

## Plan of Work

### M1. Install and configure the managed commands

Add a `shikigami` input in `flake.nix` at the qualified revision above. Lock it in `flake.lock` with its upstream toolchain intact. Check the lock diff and exclude local overrides of this input. Expose the named package through `my-packages` in `flake-modules/overlays.nix`, preserving `share/` for schema and completions. Add `home/shikigami.nix`, import it from `home/default.nix`, and set `workstation.shikigami.enable = true` only in `hosts/yujin/home.nix`. Default both that option and `workstation.shikigami.scheduler.enable` to false. Keep all installation effects under the main enable option.

Create the managed package in `home/shikigami-package.nix` as a function of the upstream package, PostgreSQL package, socket directory, port and login role. Use the shared socket and `config.home.username` on Yujin. The service uses the PostgreSQL default port 5432 and exposes no port option. Render one PostgreSQL client connection string of the form `host=/Users/shinzui/.local/state/postgresql port=5432 user=shinzui dbname=shikigami_local`.

Wrap the upstream executables and forward every argument. Force `PG_CONNECTION_STRING` for `shikigami-local` and `shikigami-agent-run`, and `DATABASE_URL` for `shikigami-migrate`. Clear inherited routing overrides such as `PGHOSTADDR` and `PGSERVICE`. Set `SHIKIGAMI_TRUST_TIER=local-operator` and default `SHIKIGAMI_BEHAVIOR_PROVIDER` to `claude-code` for the two runtime commands. Preserve explicit upstream configuration flags, the upstream schema wrapper and the unmodified launcher. Install only the managed package in the profile to avoid name collisions. The M1 checks below exercise the built profile without activation.

### M2. Make database setup part of the installation

Package `shikigami-init` with the wrappers. Factor the existing `pg-ensure-db` builder in `home/postgresql.nix` into `home/pg-ensure-db.nix` with an explicit socket argument. Keep the installed helper's current defaults and interface. Instantiate it with the same socket as each Shikigami package. Scope `PGPORT`, `PGUSER` and `PGDATABASE=postgres` to the helper, clear inherited routing overrides, and keep its bounded readiness loop. Use an exact catalog query with `psql -XAt -v ON_ERROR_STOP=1` and propagate errors before attempting creation. Preserve safe quoting for arbitrary existing helper callers.

After creation, run the managed migrator's `up`, `verify` and `verify-schema` in sequence. Exit nonzero with the failed step on any error. Use the absolute packaged init command in a Home Manager `home.activation.shikigami-init` entry after `setupLaunchAgents`, through the activation shell's `run` helper. Keep this invocation reusable so the disposable test can execute the same fragment with real and dry-run behavior. Expose the identical command on the operator's path for repair.

Add `bin/check-shikigami-local.sh` with the disposable procedure below. Prove a dry run leaves the database absent, setup works twice, and readiness and verification failures propagate. Run it before any workstation switch. Recheck the host inventory immediately before activation. If the database exists, inspect ownership and `shikigami-migrate status` with the built wrappers before adoption. Stop if ownership or migration history is unexpected.

### M3. Verify the installed workflow on Yujin

Run the coding procedure below twice in independent repositories. First use the disposable package and restart its cluster while the report is pending. Then activate Yujin with scheduling disabled. Use the installed commands for a live repository report and a second coding trial, resolving and resuming in new processes while the shared server stays up. Both trials must keep one branch commit and deliver one report with no repeated mutation or model session. Never transfer IDs, grants or state between trials.

### M4. Supervise an approved routine

Define the opt-in user LaunchAgent `com.shinzui.shikigami-local` in `home/shikigami.nix`. Use `RunAtLoad = true`, `KeepAlive.SuccessfulExit = false` and a restart delay. Set `HOME`, `USER`, `LOGNAME`, the configuration and state directories, and a path containing the managed commands, Git, Claude Code and system tools. Send standard output and errors to `scheduler.log` and `scheduler.err` under `$XDG_STATE_HOME/shikigami/logs` (normally `~/.local/state/shikigami/logs`). Create this private directory before `setupLaunchAgents`. Follow the changed-plist stop and wait logic in `home/mori-kaizen.nix` for changes and removal. A plist is the launchd job definition.

Prevent a newly loaded job from running before activation finishes. Invalidate a private readiness file before `setupLaunchAgents` and publish it atomically with the managed package identity only after successful init. Use `run` for activation side effects. On failure leave the gate closed and unload any running scheduler. After successful repair, if scheduling is enabled and the job is still absent, bootstrap its installed plist explicitly. Home Manager may skip an unchanged file. On login or restart require the matching file, bounded database readiness and both migration checks before executing the absolute managed `shikigami-local up`. A failed check must never reach `up`. Test this with a failed verifier and an invocation marker in the disposable harness. Preserve normal login startup after successful activation and document recovery by rerunning setup and activation.

The scheduler scans declarations and grants at startup. It exits successfully with nothing armed, and needs a new start after a grant change. Use the M4 trial below to prove one scheduled report, refusal after a schedule edit, a fresh grant and a clean stop. Write operator instructions in `docs/shikigami-local.md`.

## Concrete Steps

### M1. Build without switching

From Yujin as `shinzui`, include the new Nix sources in the Git index so the flake can see them. Check both host flags and build the user profile with the same local inputs as the owner build. Use Bash for all examples. Stop at any unexpected error.

```bash
cd ~/.config/dotfiles.nix
nix flake lock
git diff -- flake.lock
./bin/build.sh yujin
source bin/local-flake-inputs.sh
load_local_flake_inputs "$PWD" yujin
user=darwinConfigurations.yujin.config.home-manager.users.shinzui
nix eval --json ".#$user.workstation.shikigami.enable" "${local_flake_args[@]}"
nix eval --json .#darwinConfigurations.SungkyungM1X.config.home-manager.users.shinzui.workstation.shikigami.enable
scratch=$(mktemp -d)
profile="$scratch/profile"
nix build --out-link "$profile" ".#$user.home.path" "${local_flake_args[@]}"
(
  set -eo pipefail
  export XDG_CONFIG_HOME="$scratch/config"
  unset SHIKIGAMI_SCHEMA PG_CONNECTION_STRING DATABASE_URL
  git init -q "$scratch/repo"
  cd "$scratch/repo"
  for tool in shikigami-local shikigami-agent-run shikigami-agent-launch shikigami-migrate; do
    "$profile/bin/$tool" --version
  done
  "$profile/bin/shikigami-local" new install-smoke
  decl="$XDG_CONFIG_HOME/shikigami/agents/install-smoke.dhall"
  grep 'Routine.dhall' "$decl"
  "$profile/bin/shikigami-agent-run" --agent "$decl" --check-config
  "$profile/bin/shikigami-migrate" plan | grep -F 'shikigami depends='
)
```

Expect true on Yujin and false on Sungkyung, four versions, an absolute installed schema import, successful application diagnostics and a Shikigami migration group. M3's doctor must actually load the generated declaration.

### M2. Test installation in isolation

From the dotfiles root run the noninteractive test driver for M2. Run the second invocation at the start of M3, in a terminal with Claude Code already logged in.

```bash
./bin/check-shikigami-local.sh
./bin/check-shikigami-local.sh --live
```

Have each invocation create a private short path and start PostgreSQL 18 there. Use a cleanup trap that stops only the successfully started test cluster with `pg18 pg_ctl -D "$trial/data" -m fast -w stop`. Keep the same shell and cluster throughout a live trial.

```bash
trial=$(mktemp -d /tmp/shikigami.XXXXXXXX)
mkdir "$trial/socket"
pg18 initdb -D "$trial/data" --auth=trust --no-locale --encoding=UTF8
pg18 pg_ctl -D "$trial/data" -l "$trial/server.log" \
  -o "-k $trial/socket -p 55432 -c listen_addresses=''" -w start
pg18 psql -XAt -h "$trial/socket" -p 55432 -d postgres \
  -c "SELECT datname FROM pg_database WHERE datname = 'shikigami_local'"
```

Build the package function with the test socket, port 55432 and current role. Use a test expression in `tests/shikigami-local.nix` taking the Yujin package set and the absolute socket string. Pass that string at evaluation time, keeping the live data directory outside Nix inputs. Use the resulting executables by absolute path or first on `PATH`. Check the rendered target before any writes. Never run the entire workstation activation against a fixture.

For example, the driver can use the following expression from the dotfiles root. Have the test expression return a package containing the managed commands and the generated activation fragment. Use the same pinned Shikigami and PostgreSQL packages as the host and check their identities if local input overrides are active.

```bash
export TRIAL_SOCKET="$trial/socket"
nix build --impure --out-link "$trial/profile" --expr '
  let host = (builtins.getFlake (toString ./.)).darwinConfigurations.yujin;
  in import ./tests/shikigami-local.nix {
    pkgs = host.pkgs;
    postgresql = host.config.home-manager.users.shinzui.services.postgresql.package;
    socketDir = builtins.getEnv "TRIAL_SOCKET";
    port = 55432;
    role = builtins.getEnv "USER";
  }'
export PATH="$trial/profile/bin:$PATH"
```

Repeat the catalog query after the dry invocation and expect no row. Execute the real activation fragment twice with `PG_CONNECTION_STRING` and `DATABASE_URL` set to `host=/missing dbname=wrong`, `PGPORT=1` and `PGUSER=wrong` for the managed commands only. Expect one database on the test socket, the first migration pass to apply the schema, and only `already_applied` entries on the second pass. The first pass uses the migrator label `applied_now`. Require both verification commands to succeed. Inject a failing verifier in a test build and expect a nonzero setup result. In live mode continue through the M3 procedure before shutdown. At the end of the trial stop the cluster, disarm the stop trap and rerun init. Expect a bounded readiness error and no fallback to the workstation. Fail the driver on any missing observation.

### M3. Activate and exercise the installed commands

Finish the disposable live trial described below before switching. Then run the following from the dotfiles checkout after reviewing any existing database as described in M2. The owner build must immediately precede the administrator switch because `result` is shared by all hosts.

```bash
cd ~/.config/dotfiles.nix
pg18 psql -XAt -h "$HOME/.local/state/postgresql" -p 5432 -U shinzui -d postgres \
  -c "SELECT datname, pg_get_userbyid(datdba) FROM pg_database WHERE datname = 'shikigami_local'"
```

Continue only after a successful query and the ownership and history review for any existing row.

```bash
./bin/build.sh yujin && sudo ./bin/darwin-rebuild.sh yujin
```

In a fresh login shell outside any development environment, verify `command -v` selects each installed command. Run `shikigami-init` and expect an already migrated database. Repeat the catalog query and expect `shikigami_local|shinzui`. Run the following procedure once per trial with its own commands on `PATH`. Use a new private configuration and state directory each time, keeping the operator's real `HOME`, `USER` and `LOGNAME`. The XDG variables below select where Shikigami stores declarations, grants, approvals and reports. Keep the installed trial open for M4.

```bash
work=$(mktemp -d /tmp/shikigami-run.XXXXXXXX)
export XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state"
agents="$XDG_CONFIG_HOME/shikigami/agents"
git init -q "$work/repo"
cd "$work/repo"
git config user.name "Install Trial"
git config user.email trial@example.invalid
printf 'Fixture for the standalone operator.\n' > README.md
git add README.md
git -c commit.gpgSign=false commit -qm 'test: seed operator fixture'
base=$(git rev-parse HEAD)
claude --version
shikigami-local new install-digest --every '* * * * *'
printf '\nRead README.md using workspace tools and quote its first line in your report.\n' \
  >> "$agents/skills/install-digest/SKILL.md"
shikigami-local grant install-digest --in "$PWD"
shikigami-local doctor --workspace "$PWD"
shikigami-local run install-digest --no-confirm
shikigami-local runs
read -r -p 'Digest run ID> ' digest_id
shikigami-local runs "$digest_id"
```

Confirm only the displayed fixture grant in the terminal. Require the seeded text in the reported file, a permitted workspace read and a Claude Code session in the action record. During the disposable trial repeat the conflicting environment from M2 for all Shikigami commands. On the installed trial also run these live checks.

```bash
(
  export PG_CONNECTION_STRING='host=/missing dbname=wrong' DATABASE_URL='host=/missing dbname=wrong'
  shikigami-migrate verify
  shikigami-migrate verify-schema
  shikigami-local doctor --workspace "$PWD"
)
```

Next create a second Skill that can edit files and use Git. Review the requested permissions before confirming its separate grant. Keep the default separate worktree so the original checkout stays at `base`.

```bash
shikigami-local new install-edit
declaration="$agents/install-edit.dhall"
sed -i.bak 's/R\.reads/R.edits/' "$declaration"
printf '\nCheck status. Create only TRIAL.md containing "accepted", commit it once as "test: add trial", and report the change.\n' \
  >> "$agents/skills/install-edit/SKILL.md"
shikigami-local grant install-edit --in "$PWD"
PG_CONNECTION_STRING='host=/missing dbname=wrong' \
  shikigami-agent-run --agent "$declaration" --workspace "$PWD" --no-confirm \
  --set approval.require_outputs=local.report
shikigami-local approvals pending
```

Read the workflow and review IDs from the waiting message. Check that the request covers this run's local report. Capture the only new branch and its commit before resolving. Require zero delivered reports at this point.

```bash
read -r -p 'Workflow ID> ' run_id
read -r -p 'Review ID> ' review_id
branch=$(git branch --list 'shikigami/install-edit/*' --format='%(refname:short)')
before=$(git rev-parse --verify "$branch^{commit}")
shikigami-local ledger --run "$run_id" --limit 1000 --json > "$work/before.jsonl"
```

Only in the disposable driver's live mode, restart its database now. `pg_ctl restart` reuses the cluster's saved startup options. Confirm the same pending approval is still visible from a new process.

```bash
pg18 pg_ctl -D "${trial:?disposable trial only}/data" -m fast -l "$trial/server.log" -w restart
shikigami-local approvals pending
```

For both trials, resolve once and require the repeated request to fail specifically because the approval is gone or already resolved. Resume the existing workflow.

```bash
shikigami-local approvals resolve "$review_id"
if shikigami-local approvals resolve "$review_id"; then
  echo "Unexpected duplicate approval" >&2
  exit 1
fi
shikigami-agent-run --agent "$declaration" --resume "$run_id" --no-confirm \
  --set approval.require_outputs=local.report
shikigami-local runs "$run_id"
shikigami-local ledger --run "$run_id" --limit 1000 --json > "$work/after.jsonl"
git rev-list --count "$base..$branch"
git diff --name-only "$base" "$branch"
git show "$branch:TRIAL.md"
test "$(git rev-parse "$branch")" = "$before"
test "$(git rev-parse HEAD)" = "$base"
for phase in before after; do
  jq -r '.kind' "$work/$phase.jsonl" | sort | uniq -c
done
```

Require one commit changing only `TRIAL.md`, the expected content, one allowed commit decision and one report at `$XDG_STATE_HOME/shikigami/reports/install-edit/$run_id-0.md`. Compare `authority.decided` payloads and counts of `commit.created`, `cli-session.started`, `cli-session.restarted` and `output.delivered`. Expect the delivery count to go from zero to one, with unchanged commit and session counts and no new edit or commit decisions. Keep raw ledger files private.

### M4. Qualify launchd and leave scheduling disabled

Use the installed trial's shell and repository. For this test only, set `workstation.shikigami.scheduler.enable = true` in `hosts/yujin/home.nix` and pass the exact absolute values printed by `printf '%s\n' "$XDG_CONFIG_HOME" "$XDG_STATE_HOME"` to the job's corresponding environment fields in a temporary local edit. The job must see only the trial declarations and grants. Keep production defaults at the user's normal directories. Use a separate login shell with normal configuration for all builds and switches. Rebuild and switch Yujin as in M3.

```bash
job="gui/$(id -u)/com.shinzui.shikigami-local"
launchctl print "$job"
logs="$XDG_STATE_HOME/shikigami/logs"
tail -n 30 "$logs/scheduler.log" "$logs/scheduler.err"
shikigami-local runs
```

Match a new run after job startup to `install-digest`, the job log, a Claude Code session, a read decision and a report under the trial state directory. A manual run from M3 cannot satisfy this check. Wait for the scheduled run to finish, then change the declaration's cron expression (the five fields describing when to run) from every minute to every two minutes. Restart only the test job between runs.

```bash
sed -i.bak 's|R.every ".*"|R.every "*/2 * * * *"|' "$agents/install-digest.dhall"
launchctl kickstart -k "$job"
launchctl print "$job"
shikigami-local runs
```

Require the log to say `skipped` and `no stored approval`. Check across a due minute that there is no new run, the job exited successfully and the launch count stayed stable. Re-grant interactively and start the idle job again.

```bash
shikigami-local grant install-digest --in "$PWD"
launchctl kickstart "$job"
launchctl print "$job"
```

Confirm the changed routine runs at its new cadence. After it completes, run `shikigami-local approvals`. For each trial grant, pass its printed twelve-character digest to `shikigami-local revoke` until the edit grant and both versions of the scheduled grant are gone. Restart the test job with `launchctl kickstart -k "$job"`. Require `nothing is armed`, a zero exit and no automatic restart. Restore only the temporary scheduler and environment edits, rebuild and switch again. Expect `launchctl print "$job"` to report the service absent and no more scheduled reports. Retain only redacted evidence and document enablement, log paths, reloading after grants and disabling in `docs/shikigami-local.md`.

## Validation and Acceptance

Accept M1 when the enabled Yujin profile exposes the upstream tools and schema, the disabled host receives no installation and the offline checks pass. Accept M2 when the fifth command, `shikigami-init`, provisions exactly the intended database, converges on rerun and propagates failures. Include the dry-run and conflicting-environment evidence.

Accept M3 only with installed doctor, provider, report and decision evidence plus both successful approval recoveries. Record the two independent workflow IDs and identify which server was restarted. Accept M4 when verification failure prevents startup, the grant changes control real scheduled runs, the empty job stays idle and disabling removes the job. Record the dotfiles and Shikigami revisions, macOS and PostgreSQL versions, model CLI version and redacted results in the runbook.

## Idempotence and Recovery

Repeated setup should converge on the same database and migrated schema. Stop on a migrated-schema mismatch and inspect the installed plan and history before retrying. Keep the database, grants and run records if rolling back the dotfiles generation. Before deploying a revision with a different embedded migration plan to a populated database, take a database backup and rehearse restore in a disposable cluster. Application-generation rollback and database restore are distinct steps. For a pending approval, preserve its state directory, declaration and database. Resolve only if still pending and use `--resume` with its workflow ID. Keep old profile generations available while declarations import their schemas. Review changed imports and renew grants as needed before retiring an older generation.

If the scheduling trial is interrupted, unload just its job with `launchctl bootout "$job"` from the trial shell, restore the temporary edits and repeat the disabled switch before retiring trial directories. Never stop the shared PostgreSQL service to clean up a test. With a failed activation, correct the setup error and repeat the owner build and switch so the verified scheduler gate is republished.

## Interfaces and Dependencies

The dotfiles module consumes the shared socket and owns the pinned package, database name, CLI defaults, lifecycle hooks and optional launchd job. The PostgreSQL module owns the server and database creation helper. The installed Shikigami migrator owns the schema ledger and verification. The local run commands own operator grants, branch effects, reports and approval recovery. The operator's existing Claude Code login supplies model access.

**Revision note (2026-12-15).** Review separated offline checks from database proof, put restart recovery on its own cluster and added an activation gate and isolated grant tests so rollout can be verified without interrupting other workstation services.
