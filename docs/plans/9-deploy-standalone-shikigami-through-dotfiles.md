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
---

# Deploy standalone Shikigami through dotfiles

This is a living ExecPlan. Keep its progress, discoveries, decisions and outcomes current as implementation proceeds.

## Purpose / Big Picture

After a Yujin dotfiles switch, Shikigami should work from an ordinary Git checkout using the existing workstation PostgreSQL service and the operator's Claude Code login. A fresh installation should provision and migrate its database. The operator can create a routine, grant it access, see its report and action record, and recover a coding run paused for approval. A separately enabled launchd job can run granted routines on a schedule.

[Plan 4](4-bootstrap-persistent-shikigami-agents-and-validate-service-migration-learning.md) owns the persistent HTTP server, worker and Danwa migration workload. This plan owns the standalone local-operator workflow on Yujin.

## Progress

- [ ] M1. Build the dotfiles profile with the pinned standalone package and host-scoped configuration. Prove the generated commands find the schema and target the dedicated database even when a development shell exports conflicting database variables.
- [ ] M2. Provision and migrate a dedicated database using the shared PostgreSQL service. Prove a fresh provision, an idempotent rerun and an explicit failure when PostgreSQL is unavailable.
- [ ] M3. Activate Yujin and pass `doctor`, a model-backed repository report and a governed coding run that resumes a pending approval with one commit and one report.
- [ ] M4. Qualify opt-in routine supervision under launchd. Observe a scheduled report, a changed declaration skipped until it receives a fresh grant, and a clean stop.

## Surprises & Discoveries

- The initial dotfiles build exposed the four commands and bundled schema. That generation was never activated. Its `--check-config` reported that no source supplied `database.connection_string`.
- Yujin's PostgreSQL launch agent disables TCP listening. The shared module exposes its PostgreSQL package and Unix socket directory, and its `pg-ensure-db` helper already waits for the database server and creates a named database. A read-only inventory during planning found neither `shikigami_local` nor `shikigami` on that socket.
- The packaged runtime and migrator read different database variables. The local CLI uses `PG_CONNECTION_STRING` and the migrator uses `DATABASE_URL`. Both can take a libpq connection string pointing at the same local socket database.
- The upstream macOS trial proved the installed Claude Code bridge and approval recovery against a disposable database. The successful live trial retained the operator's normal `HOME`, `USER` and `LOGNAME`. A launchd job needs its own environment because it does not source the operator's shell configuration.

## Decision Log

- Roll out the shared Home Manager module on Yujin first. Keep its enablement in `hosts/yujin/home.nix` and keep routine supervision opt-in. This follows the workstation host-override convention and lets the operator grant a routine before enabling its schedule.
- Use `shikigami_local` in the host's PostgreSQL cluster. Treat that database as Shikigami's durable state. Use one resolved connection string for the runtime, migrations and supervisor. Keep generic database variables scoped to the processes that consume them.
- Give the managed commands the local-operator trust tier and default to the operator's existing Claude Code login. Keep grants, approval receipts, reports, local agent declarations and vendor authentication in the user's runtime state or configuration. Keep generated Nix settings free of credentials and starter repository grants.

## Outcomes & Retrospective

Implementation and live activation are pending.

## Context and Orientation

Nix-darwin builds and switches each Mac's configuration. Home Manager installs user tools, settings and per-user launchd jobs. `flake-modules/darwin-configurations.nix` composes the full hosts. `home/default.nix` imports shared user modules and `hosts/yujin/home.nix` opts into host features. The workstation bootstrap keeps credentials and mutable identity outside public Nix configuration. [Shared workstation modules ADR](../adr/1-shared-workstation-modules-and-host-overrides.md) · [Private workstation bootstrap ADR](../adr/2-selective-private-workstation-bootstrap.md)

Use `home/postgresql.nix` as the owner of the local PostgreSQL service. It runs `com.shinzui.postgresql`, publishes `services.postgresql.package` and `services.postgresql.socketDir`, and installs `pg18` and `pg-ensure-db`. `home/mori-kaizen.nix` shows a service using that socket to wait, create its own database and migrate before serving. `home/mori-rei-app.nix` shows how existing launchd services supply a login tool path and application-specific environment explicitly. `bin/build.sh` and `bin/darwin-rebuild.sh` are the supported owner-build and administrator-switch commands. They share the host-specific input overrides in `.local-inputs/yujin` when present.

The first immutable standalone package qualified on arm64 macOS was `d114ca57bee9c7fa50204d8fd5e35a88fc1bffc2`. It exports `packages.aarch64-darwin.shikigami-local` with `shikigami-local`, `shikigami-agent-run`, `shikigami-agent-launch`, `shikigami-migrate` and the Dhall schema. Use the evidence at `mori://shinzui/shikigami/plans/31-deployable-service-stack-process-compose-packaging-and-configuration`. The upstream roles share one frozen Cabal cohort, migrations have a dedicated configuration boundary, and the local vendor CLI calls tools through the governed MCP bridge. These decisions are recorded in `mori://shinzui/shikigami` at project-relative `docs/adr/0039-deployment-roles-share-a-frozen-cabal-source-closure.md`, `docs/adr/0032-the-migration-cli-keeps-a-dedicated-configuration-boundary.md` and `docs/adr/0140-cli-sessions-are-turn-mapped-model-providers-behind-a-per-run-mcp-bridge.md`. Their artifact-level Mori references are pending. For provider and workstation setup behavior, read `docs/user/routine-agents.md` and `docs/user/local-operator.md` in that same project. For live bridge qualification, see `mori://shinzui/shikigami/plans/144-run-claude-code-and-codex-as-governed-skill-model-providers-through-a-per-run-mcp-bridge`.

## Plan of Work

### M1. Install and configure the managed commands

Add the pinned Shikigami input in `flake.nix` and its lock entry. Preserve upstream's toolchain and package pins. Export the standalone derivation in `flake-modules/overlays.nix`. Add an opt-in module at `home/shikigami.nix`, import it from `home/default.nix`, and set `workstation.shikigami.enable = true` in `hosts/yujin/home.nix`. Use a separate option `workstation.shikigami.scheduler.enable`, defaulting to false.

Compose the managed package around the upstream binaries and retain its schema and completions. Build a single host connection string from `services.postgresql.socketDir`, the workstation PostgreSQL port, the local login role and `dbname=shikigami_local`. The managed `shikigami-local` and `shikigami-agent-run` wrappers set `PG_CONNECTION_STRING` for their own processes. The managed migrator wrapper sets `DATABASE_URL` for its own process. Override inherited generic values in these wrappers so a command invoked inside an unrelated development shell targets the managed database. Keep the existing command-line configuration interface and argument forwarding. Give local runs the local-operator trust tier and a default Claude Code provider. Test `new` and the migration `plan` from outside both source checkouts, plus config resolution with conflicting inherited variables. Check the configured database target without printing credentials.

### M2. Make database setup part of the installation

Use a single packaged `shikigami-init` command to wait for PostgreSQL, ensure `shikigami_local` exists, apply the installed migration plan, and run `verify` and `verify-schema`. Reuse `pg-ensure-db` by referencing its existing derivation. If it needs to be published to other Home Manager modules, expose it alongside the existing PostgreSQL package and socket options in `home/postgresql.nix`. Keep connection settings local to the helper and pin the socket and port for both creation and migration. Return an actionable error when readiness or any migration command fails.

Run `shikigami-init` from a Home Manager activation entry ordered after `setupLaunchAgents`, using Home Manager's `run` helper so dry runs leave the database alone. The same command is the operator's explicit repair entry point. Exercise the generated hook on a disposable PostgreSQL cluster before the workstation switch. Check fresh creation, a second setup reporting no newly applied migrations, and failure if the socket is unavailable. If an existing `shikigami_local` appears before rollout, inspect its owner and migration history before adopting it.

### M3. Verify the installed workflow on Yujin

Switch the built Yujin generation. Run the installed CLI from a disposable Git repository with a clean shell and the operator's existing Claude Code login. Run `doctor` after scaffolding a routine, grant it for that repository, and record the report and corresponding read decision. Use a second disposable Skill with `R.edits` for a controlled file change and a commit on a run branch. Require approval for its local report through `approval.require_outputs=local.report`. Once the run prints its approval and run IDs, resolve the review in another invocation and resume the same run. Verify a single branch commit, a single delivered report and no second mutation or model session during resume. Exercise PostgreSQL restart during the same sequence in the disposable cluster so Yujin's shared database service can continue serving its other applications.

### M4. Supervise an approved routine

Define the opt-in user LaunchAgent `com.shinzui.shikigami-local` in `home/shikigami.nix`. Launch `shikigami-local up` after a bounded readiness and schema check. Set its home, login identity and executable search path explicitly using the existing workstation launchd patterns, and configure logs in the user's state directory. Use failure-only restart behavior. `up` exits successfully when there are no armed routines, so an empty grant store must leave the job idle. Adopt the existing Home Manager behavior for reloading a changed agent definition. Enable the job for qualification after granting a disposable scheduled routine, require a report produced by the launchd process, and confirm a changed declaration stays skipped across a supervisor restart. Stop the disposable schedule and record how to enable or disable the job in a short runbook.

## Concrete Steps

Build and switch from the dotfiles checkout on Yujin. Inspect the database first using the PostgreSQL version installed by dotfiles. Use the socket directory published by the host. Its current default resolves to the path below.

```bash
cd ~/.config/dotfiles.nix
pg18 psql -XAt -h "$HOME/.local/state/postgresql" -d postgres \
  -c "SELECT datname FROM pg_database WHERE datname = 'shikigami_local'"
./bin/build.sh yujin
sudo ./bin/darwin-rebuild.sh yujin
```

Before activation, expect an empty database query for a fresh installation and a successful build. Afterwards, rerun `shikigami-init` and expect the database to exist and migrations to report `already_applied`. From a fresh shell in a disposable, initialized Git repository, run the routine acceptance below. Add a short repository-summary instruction to the scaffolded Skill before granting it.

```bash
shikigami-local --version
shikigami-init
shikigami-local new install-digest --every '* * * * *'
shikigami-local grant install-digest
shikigami-local doctor --workspace .
shikigami-local run install-digest --no-confirm
shikigami-local runs
```

For the coding case, scaffold a second Skill, replace `R.reads` with `R.edits`, and instruct it to add one disposable file and commit it. After granting it, use the printed IDs as `review_id` and `run_id`.

```bash
shikigami-agent-run --agent "$declaration" --workspace "$PWD" --no-confirm \
  --set approval.require_outputs=local.report
shikigami-local approvals pending
shikigami-local approvals resolve "$review_id"
shikigami-agent-run --agent "$declaration" --resume "$run_id" --no-confirm \
  --set approval.require_outputs=local.report
shikigami-local ledger --run "$run_id"
```

When supervision is enabled and a routine is granted, check `launchctl print "gui/$(id -u)/com.shinzui.shikigami-local"`, inspect the job's logs and use `shikigami-local runs` to match the scheduled run ID to its report. Record the exact commands and evidence in `docs/shikigami-local.md`.

## Validation and Acceptance

- The Yujin build and profile expose all four upstream commands plus the generated setup command from a clean shell. `new` loads its installed Dhall schema and `doctor` passes. With conflicting inherited generic database settings, the installed commands still use `shikigami_local`. Verify the managed installation is disabled on a host without the opt-in.
- The database is created once on the intended socket and passes `verify` and `verify-schema`. A second setup changes no migration state. A failed verification stops setup and prevents the optional supervisor from running routines.
- Both the scheduled report and the coding change use the chosen live provider. The report and tool decisions identify the run. The changed declaration requires a fresh grant. The coding run records one commit and one report after approval recovery, and a second resolution is refused.
- The supervision trial proves start, report delivery, changed-grant refusal and stop. In an empty installation, the launch agent exits normally without a restart loop. Record the dotfiles and Shikigami revisions, macOS and PostgreSQL versions, model CLI version, and redacted run evidence.

## Idempotence and Recovery

Repeated setup should converge on the same database and migrated schema. Stop on a migrated-schema mismatch and inspect the installed plan and history before retrying. Keep the database, grants and run records if rolling back the dotfiles generation. Before deploying a revision with a different embedded migration plan to a populated database, take a database backup and rehearse restore in a disposable cluster. Application-generation rollback and database restore are distinct steps. For a pending approval, resolve the existing review and use `--resume` with its workflow ID.

## Interfaces and Dependencies

The dotfiles module owns the pinned package, local socket, database name, CLI defaults, lifecycle hooks and optional launchd job. The PostgreSQL module owns the server and database creation helper. The installed Shikigami migrator owns the schema ledger and verification. The local run commands own operator grants, branch effects, reports and approval recovery. The operator's existing Claude Code login supplies model access.
