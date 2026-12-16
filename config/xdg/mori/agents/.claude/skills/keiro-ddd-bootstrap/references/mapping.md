# Field-by-field mapping: keiro-dsl → DDD records

Lookup detail for Step 4 of `../SKILL.md`, which holds the rules (what becomes a
record, how to classify coordinators, what the loader enforces). This file says where
each field's value comes from and does not repeat those rules. "Inferred" in a table
means the value needs a `-- REVIEW:` comment.

## Aggregate

| Field | Source |
|-------|--------|
| `key` | Kebab-case aggregate name (`ActionRun` → `action-run`). |
| `name` | The name with spaces (`Action Run`). |
| `context` | The context key. When the file imports `Schema`, also set `contextRef` (kind `DddContext`) through one shared `let` binding. Do not import `Schema` only for this. |
| `commands`, `events` | Every `command` and `event` name, in spec order. |
| `description` | The node `doc`, else a doc or Haddock that describes the concept. Omit when there is none. |
| `invariants` | See below. |
| `size`, `throughputPerDay` | Omit. |

Sources for `invariants`, richest first:

- **Docs and transition notes.** An aggregate review, an ADR, a user guide, or the
  `note` comment above a transition often states the rule outright.
- **Business guards** (`businessGuards`).
  `divertStatus != TotalDivert || lifeCriticalOverride` becomes "A transfer
  reservation cannot be held at a hospital on total divert unless the patient's case
  is life-critical."
- **Named rejections** (`rejections`, `outcome rejected E.X`).
  `FocusRejection.FocusNotFound` on `NotCreated -- UpdateFocus` becomes "A focus must
  exist before it can be updated or retired."
- **`no-op` outcomes** state idempotency: "Creating a focus that already exists
  changes nothing."
- **Terminal states**, when they matter to the business: "A completed action run
  accepts no further commands." Skip them for trivial lifecycles.

## `router` → Reactor

| Field | Source |
|-------|--------|
| `key`, `name` | Runtime `name "…"` (already kebab-case), else the node name. |
| `trigger`, `consumes` | The router's `input`, kind `Event`. When the input record carries an integration event accepted by an `intake`, use that event's name. |
| `emits` | One `Command` per `dispatch-each`. |
| `actions` | For example "Dispatch RequestTransferReservation to each resolved Reservation". Mention a `resolve … via read-model X` lookup. |
| `idempotencyStrategy` | From `dispatch-id strategy=uuidv5 from=(…)`: "Deterministic command id (uuidv5 of name, key, source event id, target stream, occurrence); duplicates are acknowledged." |
| `implementation` | `"keiro-dsl router <Name> (<spec>:<line>)"`. |
| `implementationRef` | Kind `KeiroRouter`. |
| `participants` | The target aggregate's context, when it is not this one. |

A router that resolves its targets through a read model is still stateless.

## `process` → ProcessManager

| Field | Source |
|-------|--------|
| `key`, `name` | Runtime `name`. |
| `durableState` | The saga aggregate's registers, plus its lifecycle if useful ("lifecycle: Waiting → Scheduled → Fired"). |
| `correlationKeys` | The field in `correlate input.<field> via …`. |
| `correlationRule` | The `correlate` clause in words: "One instance per actionRunId". |
| `transactionBoundary` | "The saga advance, its follow-up dispatch, schedule and cancel intents, and the source event's checkpoint commit in one append." Language 6 states this. For Language 5 and earlier it is inferred. |
| `consumes` | Each `input` or `on X`, kind `Event`. |
| `emits` | Each `dispatch Agg@… Cmd` and each timer's `fire dispatch …`, kind `Command`. Leave out the saga's own `advance` commands: they are internal. |
| `timers` | One per `timer`: `key` = timer name, `name` = spaced words, `deadline` = the `fireAt` expression in words ("5 minutes after the observed tick"), `emits` = the command it fires. |
| `idempotencyStrategy` | From `dispatch-id`, as for routers. |
| `retryPolicy` | From `on-failed Retry`, `on-ambiguous Retry`, and a timer's `max-attempts N`. |
| `deadLetterPolicy` | From `rejected => halt`, `poison => halt`, and a timer's `dead-letter "…"`. |
| `repairProcedure` | Not in the DSL. Look in the `ProcessHoles` module and the docs. Otherwise write the most specific true statement you can; it is inferred. |
| `replayEvidence` | "Instance state is rebuilt from the saga stream (category `<category>`)." |
| `implementation` | The keiro-dsl process plus the `ProcessHoles` module path. |
| `implementationRef` | Kind `KeiroProcess`. |
| `participants` | The target's context, when it is remote. |

## Hand-written process manager

Read the module. The fields come from the code instead of a `process` node:

| Field | Source |
|-------|--------|
| `key`, `name` | The manager's runtime name (often a `…ManagerName` constant), else the module's concept name. |
| `durableState` | When its state stream is a spec aggregate (`isHandWrittenSaga`), that aggregate's registers and lifecycle. Otherwise what the module persists. |
| `correlationKeys`, `correlationRule` | How the module derives its state stream id from the input (for example `promotionStream signalId`). |
| `consumes` | The events its input type wraps. |
| `emits` | The commands its actions dispatch; each timer's fire command. |
| `timers` | Each timer it schedules, with the deadline as the code computes it. |
| `transactionBoundary`, `retryPolicy`, `deadLetterPolicy` | What the module and its worker do. Inferred when you reason from keiro's general behaviour instead of from this code. |
| `repairProcedure` | Docs or runbooks. Otherwise inferred. |
| `replayEvidence` | "Instance state is rebuilt from the `<category>` stream" with the category the module uses (`streamCategories`). |
| `implementation` | The module names: the manager and the worker that runs it. |
| `implementationRef` | Not a keiro kind. Name the state aggregate's keiro reference in the evidence comment. |

## `workflow` → DurableWorkflow

| Field | Source |
|-------|--------|
| `key` | Kebab-case node name. |
| `name` | Spaced words. |
| `definitionId` | Runtime `name "…"`. |
| `definitionVersion` | `"1"` unless `patch` ids exist. Then the version is inferred. |
| `versioningPolicy` | The `patch` ids and what they guard. With none, write "No versioning patches are declared for this definition." That states a fact about the spec and not a policy, so it is inferred. |
| `journal` | `name` = `"wf:<runtime-name>"`, `persistence` = "keiro event store (PostgreSQL), one stream per workflow instance". Omit `retention` unless the docs state it. |
| `steps` | One per `step` and per `child`, in order. `key` = label, `name` = spaced label, `description` = the result type ("returns ProfileResolution") or "starts child workflow …". `idempotencyStrategy` = "Result journaled under the step label; replay returns the recorded result without re-running". Steps run at least once, so the strategy is inferred unless the hole module shows how side effects are deduplicated. |
| `externalWaits` | One per `await`: `callbackIdentity` = "workflow id + wait label", `wakeSource` = the `operation … signal <label> of <Workflow>` that delivers it, else inferred. |
| `timers` | One per `sleep`, `deadline` from `after <field>`. |
| `wakeSources` | The signal operations and the timers. |
| `progressMechanisms` | `["journaled step completion"]`, plus `"continue-as-new"` when present. |
| `consumes`, `emits` | Only when evidenced. The `in` type is usually a job, not an event. |
| `terminalPolicy`, `replayEvidence`, `recoveryProcedure` | Required text the DSL never states. Write the narrowest statement that is true of keiro, such as "Completion is recorded once in the journal; a finished instance is not resumed". Each is inferred. |
| `implementation` | `"keiro-dsl workflow <Name> (<spec>:<line>)"`. |
| `implementationRef` | Kind `KeiroWorkflow`. |

## Hand-written reactor

| Field | Source |
|-------|--------|
| `key`, `name` | The subscription or consumer name the module registers, else the module's concept name. |
| `trigger`, `consumes` | The event or events the handler decodes. |
| `emits` | The commands it runs. For a call to another service, the operation it invokes, named as that service names it when you can tell. |
| `actions` | One line per effect, in the order the handler performs them. |
| `idempotencyStrategy` | What makes a redelivery harmless: deterministic ids, a write-once record, a rejection the aggregate returns once it has moved on. |
| `description` | What the reaction is for, from the module header. |
| `implementation` | The module names. |

## Context mappings

The registry commands in Step 3, item 5 match an emit in one service to an intake in
another when both name the same contract and the same physical topic. Only services
that have registered a keiro topology appear, this one included once it is
registered. A `schemaVersion` mismatch they report belongs in the mapping's `notes`.

- **Outbound.** An `emit` with a `publisher` on contract `C`, topic literal `T`, or a
  hand-written outbox publisher: this context is upstream of a `PublishedLanguage`.
  The downstream side is whoever has an `intake` for `T`. If the registry has no
  match, run the inventory on the candidate services and compare topic literals
  (`contracts[].topics` values).
- **Inbound.** An `intake` of topic `T`, or a hand-written inbox consumer: this
  context is downstream. The upstream side is the producer the registry reports, else
  the service named by `emit … source "…"` (for example `source "shinzui/kotei"`). The
  stance is usually `Conformist` when the contract is consumed as it is, and
  `AnticorruptionLayer` when a handler or hole translates it into local commands. Read
  the handler before choosing. The choice is inferred.
- **Synchronous calls.** A client of another service's API (HTTP, gRPC, token
  verification) is a mapping too, though no integration node declares it. The service
  being called is upstream, because the caller depends on its model. The stance is
  `Conformist` when the caller uses the other service's terms as they are, and
  `AnticorruptionLayer` when a port or adapter translates them. Direction and pattern
  are both inferred. The inventory does not list these clients. Find them from the
  README, the `dependencies` in `mori.dhall`, and modules named for a client, a port,
  or the other service.
- `notes` holds the contract and topic names, or the API. Omit `teamRelationship`
  unless the docs describe the teams.

Mori builds a mapping's own reference by joining the two endpoints with `/`, so an
endpoint must not contain one if the reference is to resolve. A project URI does
(`mori://shinzui/mori/okf/bug-reports/concepts/BUG-5`), and so does a bare
`namespace/name`, which breaks the reference in the same way and is not a recognised
form either. A topic endpoint such as `"kafka:kotei.forge.webhook.v1"` is fine. Do
not work around the bug with a made-up endpoint form: the project URI is what the
fix is specified for, and other text would have to be rewritten later.

## Message flows

Each step is `{ order, message, kind, from, to }`, with `contents` for the field list
when a contract event names one. The chain to trace:

```text
operation or intake event → router/process/reactor → Command → aggregate → Event → emit contract event
```

A topology at schema `/2` records `feeds` edges from an intake to the processes and
routers behind it. `mori keiro participants` prints them indented under the consumer
intake. They are extracted evidence for the intake → coordinator hop.

`order` is the reading order. When one event has several independent consumers, give
each its own flow, or list their steps one after another and say in the flow's
`description` that they do not depend on each other.

## Glossary

Candidates: aggregate names, business `enum` types (their constructors are the
vocabulary), `id` types that name a domain concept, business state names, and
rejection names. Scope each term with `context`. Record `aliases` when the specs and
the docs use different words for one thing.

## Verification

Leave `coveragePercent` unset unless you measured it. `dhall-examples.md` shows the
record.
