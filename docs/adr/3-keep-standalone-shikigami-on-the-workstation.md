# Keep standalone Shikigami state on the workstation

Date: 2026-12-15

Status: Accepted

## Context

Standalone Shikigami uses a workstation login to run routine agents in local
Git checkouts. Its run journal, approval records and local artifacts must
survive switches and allow an operator to resume a pending run.

## Decision

Enable the shared Home Manager module per workstation. Use a dedicated
`shikigami_local` database on the shared PostgreSQL Unix socket. The managed
commands pin a common database target for the runtime and migrations, and
Home Manager provisions and verifies the schema during activation. Keep
repository grants, reports, declarations and vendor credentials in user state
and configuration.

Enable routine supervision independently. A launchd process can start during
activation or on a later login. It requires a private readiness file for its
package generation, plus successful migration and schema checks, before it starts
running routines.

## Consequences

A dotfiles rollback and a database restore are separate operations. Resume a
run with the database and user state that recorded its pending approval. Review
the schema-import paths in active declarations before pruning old generations.
The [operator runbook](../shikigami-local.md) describes repair and scheduling.
