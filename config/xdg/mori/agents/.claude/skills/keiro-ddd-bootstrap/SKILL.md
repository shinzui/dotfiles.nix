---
name: keiro-ddd-bootstrap
version: "0.4.1"
description: >
  Bootstrap the two mori extensions of a keiro service: mori/keiro.dhall, which declares
  the service's committed keiro-dsl service-topology document, and mori/ddd.dhall, a DDD
  model drafted from the keiro-dsl specs, the docs, and the hand-written coordination
  code, with the evidence behind every value recorded and every inference marked for
  review.
  TRIGGER when: user wants to create, seed, bootstrap, or refresh mori/keiro.dhall or
  mori/ddd.dhall for a keiro service, asks to "declare the keiro topology in mori", or
  asks to "derive the DDD model from the keiro DSL/specs".
argument-hint: [project-path]
user-invocable: true
---

# keiro-dsl → mori keiro + DDD bootstrap

You are bootstrapping two mori extension files for a service built on the keiro runtime.

| File | Records | How it is produced |
|------|---------|--------------------|
| `mori/keiro.dhall` | What the service is: one `KeiroWorkspace` per keiro service, pointing at its committed service-topology document. | Mechanical: keiro-dsl generates the document, you declare it (Step 1). |
| `mori/ddd.dhall` | What the service means: subdomains, bounded contexts, aggregates, coordinators, context mappings, message flows, glossary. | Drafted from the specs and the prose around them (Steps 2 to 5). |

Do the keiro file first. Once it is declared, every DSL process, router, and workflow
has a reference `mori://<ns>/<project>/keiro/<kind-plural>/<service>/<name>`, and the
DDD coordinators point at those through `implementationRef`.

## Evidence grading

The keiro declaration takes no judgment. The DDD draft does, and it is only useful if
a reader can tell fact from guess. Record as much as the evidence supports and no
more, and grade every DDD value:

- **extracted**: copied or mechanically renamed from a DSL node.
- **evidenced**: a paraphrase of something you read, such as a spec comment, a doc, an
  ADR, a Haddock, or hand-written code.
- **inferred**: your judgment. Put a `-- REVIEW:` comment on the value saying what you
  inferred it from.

Put a Dhall comment on every record naming its evidence, with file and line. Comments
stay in the file and never reach the registry, so the registry holds clean prose and
the file shows where each claim came from. When an optional value has no evidence,
leave it out instead of inferring it.

keiro-dsl is implementation evidence and not the domain model. `mori help ddd` says:
"terms such as 'awakeable' do not enter Mori's portable schema." Translate keiro
vocabulary into business language, and choose DDD kinds by behaviour, not by keiro
node kind.

## Reference files

SKILL.md holds the workflow and the rules. Lookup detail is in `references/`, beside
this file (`<skill-dir>` below is the directory that holds both). Read each file when
its step starts:

- `references/keiro-dsl.md`: spec layout, every inventory field, the keiro-dsl
  toolchain. Steps 1 and 2.
- `references/mapping.md`: where each field of each DDD record comes from. Before
  Step 4.
- `references/dhall-examples.md`: validated `keiro.dhall` and `ddd.dhall` examples.
  Before writing either file.
- `references/merge-mode.md`: what to keep, add, and report when a file already
  exists. When Step 0 finds one.

The binary is the authority on schema and rules: `mori help keiro`, `mori help ddd`,
`mori help ddd-decomposition`, `mori keiro print-schema`, `mori ddd print-schema`.

Some agent runs allow only declared commands, one plain command per call, with no
pipes, redirection, or shell variables. Every command below runs that way, except
generating a topology document (Step 1). Such a run may offer the inventory script
as a launcher such as `keiro-inventory`. When it refuses something a step needs,
report that instead of working around it.

## Step 0: Preflight

Run every command from the project root. Read `mori.dhall`, and look for
`mori/keiro.dhall`, `mori/ddd.dhall`, and `mori/ddd/`. Then run:

```bash
mori schema pin              # the commit and hashes every import must use
mori validate                # current state; read the warnings
mori validate --check-refs   # baseline to compare against in Step 6
mori identity show           # stable id in the manifest and the registry
python3 <skill-dir>/scripts/keiro_inventory.py . --summary
```

The summary opens with one `workspace` line per keiro service and one `topology` line
per committed topology document. Settle four things before Step 1.

1. **Is this a keiro service?** It is when the working tree has `.keiro-workspace` or
   `.keiro` files, which the summary shows. That check is the reliable one.
   `mori registry dependents shinzui/keiro` lists projects that declare keiro in
   `mori.dhall`, so it misses services that build on keiro without declaring it and
   includes projects that only mention it. With no spec files (the script says so and
   exits 1), the service uses keiro only through hand-written Haskell: skip Step 1
   and tell the user the model will be thinner.
2. **Merge mode.** If `mori/keiro.dhall`, `mori/ddd.dhall`, or `mori/ddd/` exists, that
   file is in merge mode. Read `references/merge-mode.md` and never regenerate over
   it: what a person wrote is worth more than what you can extract.
3. **Schema pin.** `mori.dhall` and every `mori/*.dhall` must import the mori-schema
   commit that `mori schema pin` prints, because the binary decodes them against it
   and an older commit may lack the keiro and ddd extensions. `mori schema upgrade`
   repins `mori.dhall` and nothing else. (`mori schema migrate` without `--apply`
   checks content migrations only and says "up to date" on a stale pin.) Repin every
   other file under `mori/` by hand: edit the commit in its import URL, then check
   that its sha256 equals the matching line of `mori schema pin`. A hash can stay the
   same while the URL still has to move, and `mori schema migrate --file … --apply`
   has reported success without moving it. Repinning is its own change, committed
   separately from the bootstrap.
4. **Stable id.** If `mori validate` warns that the project has no `stableId`, run
   `mori identity mint --write`, which inserts one into `mori.dhall`. The id keeps the
   project one identity across renames and registries, and `mori registry push`
   refuses an own or fork project without one. Mint once: when `mori identity show`
   already shows a stable id, keep it. Commit it as its own change.

## Step 1: Declare the keiro extension

The keiro extension records each service's committed service-topology document.
Mori reads only that document, never the `.keiro` files. It checks each member's
sha256 for staleness, and `mori register` indexes every component.

Declare one `KeiroWorkspace` per service: per `.keiro-workspace` manifest, or per
single `.keiro` file when the service has no manifest.

**Find the document** in the summary's `topology` lines, which give each document's
path, schema id, service, and generating keiro-dsl version. Do not open a document to
read it: it is one long line of JSON. Projects often keep a second identical copy for
a package to embed. Declare the service once, with the copy the project's own check
recipe names (look in the justfile for `keiro-dsl topology … --check` or
`--topology-out`), else the one beside the manifest.

**If there is none, keiro-dsl must generate it.** Never write or patch the JSON by
hand: mori rejects unknown schema ids, node kinds, and relations, and a hand-made
document misrepresents the service.

```bash
keiro-dsl topology domain/<svc>.keiro-workspace --format json > domain/<svc>.service-topology.json
```

- The command prints to standard output and has no output-file option, so it needs
  shell redirection. A run that forbids redirection cannot create the document.
  There, the document has to be generated and committed before the run, or keiro
  needs an `--output` flag: say so in the report.
- `keiro-dsl topology` exists from keiro-dsl 0.26.0.0. A service on an older keiro
  needs a newer binary, which reads older workspaces.
- Use the project's own recipe when it has one. If the recipe is `keiro-dsl scaffold`,
  ask first, because scaffold also rewrites generated code. Otherwise put the document
  beside the manifest. It is a new file the user must commit.
- When you cannot generate it, leave that service out of `mori/keiro.dhall`, give the
  user the exact command, and continue with the DDD model.

**Write the declaration** from `references/dhall-examples.md`:

- `service` equals the document's `service` field. It is not a context key you
  renamed for the DDD model, and not the spec `context`.
- `topology` and `workspace` are project-relative paths. Always set `workspace`, to
  the manifest or the single `.keiro` file: mori resolves member paths from it, which
  matters when the document does not sit beside its sources.
- Add `description` only when the README or `mori.dhall` gives a business sentence.

**Validate and list the components:**

```bash
mori keiro validate --strict    # declaration and documents; a stale document fails
mori keiro show                 # counts per kind and every component's reference
```

A stale document is regenerated with the command that produced it, never edited. If
mori rejects the document's schema id, report it: a newer keiro-dsl can emit an id
this binary does not accept yet (`mori help keiro` lists those it does).

Keep the `mori keiro show` listing. It is the authority for `implementationRef` keys
in Step 4 and a cross-check on Step 2: a node in one list and not the other means the
inventory misread a spec, so read that region by hand.

## Step 2: Inventory the specs and the Haskell around them

`scripts/keiro_inventory.py` reads the specs as source text, keeping the `#` comments
that carry the rationale, and scans the Haskell for coordination the specs do not
declare. Read the Step 0 summary in full, then pull detail as you need it:

```bash
python3 <skill-dir>/scripts/keiro_inventory.py . --only domain/<spec>.keiro   # full JSON for one spec
python3 <skill-dir>/scripts/keiro_inventory.py .                              # full JSON for the service
```

The workspace's `spec` lines are the member set. The inventory reads only members and
lists other `.keiro` files (scratch copies, sketches, fixtures) under `notes`: they
are not part of the service unless the user says so. `references/keiro-dsl.md`
explains every field. Three classifications matter most:

- `guardKind: "identity"`: the guard only compares a command field with a register,
  which pins a command to its own stream. It is not a business invariant.
- `isSaga: true`: a DSL `process` names this aggregate as its saga. It is
  process-manager state, not a domain aggregate.
- `isHandWrittenSaga: true`: no DSL process names the aggregate, but a hand-written
  `Keiro.ProcessManager` module builds its stream. It is probably that manager's
  state. Confirm by reading the module (Step 4).

`haskellCoordination` lists modules by what they import: keiro's process manager,
router, workflow, timer, queue, inbox, and outbox modules, and event-log
subscriptions. A `subscription` module is a reactor, a projection, or plumbing, and
only reading it tells which. The list can also miss a coordinator built another way,
so check the README and the ADRs for workers it does not show.

If a spec reports `unknown` top-level lines, read that region of the file by hand.

## Step 3: Read what the DSL cannot hold

The DSL has no description clause, so meaning lives elsewhere. Read in this order and
stop when you have enough:

1. **Spec comments**: the file `headerDoc`, each node's `doc`, each transition's
   `note`.
2. **Project docs**: `README.md` and what it links to, `docs/adr/`, `docs/user/`, an
   aggregate or model review (`docs/audits/`, `docs/evidence/`), which is often the
   best source of invariants, and the `description` in `mori.dhall`.
   `mori registry docs <ns>/<name>` lists the curated ones.
3. **Hole modules** from `holeModules`. A hand-written hole may carry a Haddock that
   explains a rule the DSL cannot express. Generated `BehaviorHoles.hs` and `Holes.hs`
   often hold only behaviour witnesses and fixtures: open one, and if it has no
   prose, skip the rest and rely on the docs.
4. **Hand-written coordination** from `haskellCoordination`. Many services declare no
   process, router, or workflow nodes and keep their coordinators in Haskell. Read
   each module's header and handler for what it consumes, what it emits, and whether
   it owns state or timers.
5. **Neighbouring services.** `mori keiro participants --contract <Name>` or
   `--topic <literal>` (it needs a filter) and `mori keiro graph` match publishers to
   subscribers across registered topologies, `mori keiro services` lists them, and
   `mori ddd search --project <ns>/<name>` shows which counterparts have a DDD model
   whose context keys you can reference.

Two guides help classify what you find (`mori path` resolves them):
`mori://shinzui/keiro-runtime-patterns/docs/messaging-process-managers` and
`mori://shinzui/keiro-runtime-patterns/docs/keiro-durable-workflows`.

## Step 4: Map onto the DDD model

`references/mapping.md` gives the source of every field. The rules are here.

| keiro-dsl or code | DDD record | Grade |
|-------------------|-----------|-------|
| workspace `service` | `BoundedContext` | key extracted |
| (not in the DSL) | `domain`, `Subdomain`, context `purpose` | evidenced from docs, else inferred |
| `aggregate` that is not process-manager state | `Aggregate` | extracted; invariants evidenced |
| `router` | `Reactor` | extracted and evidenced |
| `process`, its saga aggregate, its timers | `ProcessManager` | extracted; policies often inferred |
| `workflow`, its signal and run operations | `DurableWorkflow` | extracted; policies inferred |
| hand-written coordination module | by the decision ladder | evidenced from code |
| `contract`, `emit`, `publisher`, `intake`; inbox and outbox modules; clients of another service | `ContextMapping`, `MessageFlow` steps | edge extracted or evidenced |
| `operation command/query` | flow entry step | extracted |
| `id`, `enum`, aggregate, state, and rejection names | `GlossaryTerm` candidates | definition evidenced |
| `readmodel`, catalog nodes, `workqueue`, `dispatch`, `mapped`, `wire`, `snapshot` | none | mention in `implementation` text or omit |

### Contexts and subdomains

- Default to one bounded context per keiro service, with `key` = the workspace
  `service` in kebab-case. The spec `context` is a code-generation namespace:
  sometimes a business name, sometimes plumbing such as `context modules`. Never use
  a plumbing namespace as a context name. Split into several contexts only when the
  docs describe separate models or the specs declare several business contexts with
  separate vocabularies, and say which you did and why.
- `purpose` is one or two business sentences from the README or `mori.dhall`.
- Omit `status` for an established service. Set `Emerging` when the docs or the
  `lifecycle` in `mori.dhall` call it experimental or early, and `Deprecated` or
  `Sunset` when they say it is being retired. Mark it `REVIEW` unless a doc states the
  status outright.
- Subdomains and `domain` are never in the DSL. Propose them from the docs. `kind` and
  `evolution` are inferred unless a doc states them. With thin evidence, write one
  subdomain and say so instead of inventing a taxonomy.

### Aggregates

- Write one `Aggregate` per spec aggregate, except process-manager state: an
  aggregate with `isSaga` true, or one with `isHandWrittenSaga` true once the module
  confirms that the stream is the manager's own state and not the target it
  dispatches to. Those become the `durableState` of a `ProcessManager`. They have no
  business identity of their own, and listing them as aggregates too misstates the
  model.
- `commands` and `events` are the spec's names, in spec order. Keep retiring and
  deprecated events, which still exist in streams, and note them in a comment.
- `invariants` are business statements, one rule each, drawn from the docs, business
  guards, named rejections, `no-op` outcomes, and terminal states that matter. Never
  copy a guard expression. Leave out identity-only guards; give their count in the
  report.
- `description` comes from the node's `doc` or a doc that describes the concept.
  Otherwise omit it. A restatement of the state list is not a description.
- An event-sourced aggregate that also coordinates other aggregates (`Workflow` in
  `mori://shinzui/mori`, for example) stays an `Aggregate`, and its coordination role
  gets a `ProcessManager` as well.

### Coordination: the decision ladder

`mori help ddd` defines three kinds. Choose by behaviour, never by a keiro type name
or by a name such as "Workflow":

1. **Reactor.** A stateless, idempotent reaction to events. It owns no durable
   per-instance state and no deadline.
2. **ProcessManager.** One correlated instance owns durable state, reacts to events by
   issuing commands, and may own timers, retries, dead-lettering, and repair.
3. **DurableWorkflow.** A versioned definition resumes an imperative continuation from
   a journal across named steps, waits, and timers.

The DDD loader enforces the rules below. Step 6 says how a violation shows, which is
not through plain `mori validate`.

- Keys are unique within each kind, and glossary terms are unique. Names and terms
  are not empty.
- A coordinator's `context` is a local context key, so a model with coordinators
  declares its context. Each `participants` entry is a local context key or has a
  `participantRefs` companion. Each `flows` entry is a local flow key or has a
  `flowRefs` companion.
- A typed ref sets `kind` and `key` together, uses the kind its field expects, and
  names a key present in its text sibling.
- **Reactor:** `trigger` is an `Event` and also appears in `consumes`. `actions` is
  not empty. `idempotencyStrategy` is not blank. `ownsDurableState` and `ownsTimers`
  are `False`.
- **ProcessManager:** `durableState` and `correlationKeys` are not empty.
  `correlationRule`, `transactionBoundary`, `idempotencyStrategy`, `retryPolicy`,
  `deadLetterPolicy`, `repairProcedure`, and `replayEvidence` are not blank.
- **DurableWorkflow:** `steps` is not empty. `definitionId`, `definitionVersion`,
  `journal.name`, `journal.persistence`, `terminalPolicy`, `versioningPolicy`,
  `replayEvidence`, and `recoveryProcedure` are not blank. Step keys and wait keys
  are unique. Every step has an `idempotencyStrategy`, and every wait has a
  `callbackIdentity` and a `wakeSource`.
- Timer keys are unique within a coordinator, and each timer has a key, a name, a
  deadline, and an emitted message.

A required field the evidence does not cover still needs text. Write the narrowest
statement that is true and mark it `REVIEW`. Do not drop the record.

**Hand-written modules.** Classify each one with the ladder after reading it. For each
process manager, find the stream it keeps as its own state, which settles
`isHandWrittenSaga`. Do not write a record for a module you have not read: list it in
the report as a candidate.

**Cases the ladder does not settle by itself:**

| Situation | Model it as | Reason |
|-----------|-------------|--------|
| It reacts to an event and schedules a durable timer, but keeps no state stream | `ProcessManager`: `durableState` is the pending timer, `correlationKeys` is its key, and `replayEvidence` says there is no coordinator stream and what is authoritative instead. Mark the classification `REVIEW`. | A reactor may not own a deadline, and the loader rejects `ownsTimers = True`. |
| It writes a write-once record (a decision, a receipt) and later only checks that it exists | `Reactor` with `ownsDurableState = False` and the record described in `idempotencyStrategy`. `REVIEW` unless you read every reader of that stream. | The record makes the reaction idempotent. It does not carry an instance from one message to the next. A record that later messages read or replace to decide what to do is process-manager state, whatever else the worker does. |
| One worker handles several events | One reactor per distinct reaction, not per worker and not per event. Events with different effects are separate reactors sharing an `implementation`. Events handled alike (a mirror that applies each fact to another system) are one reactor: all of them in `consumes`, the first as `trigger`, `actions` saying each one triggers it, and a `REVIEW` marker, because the schema describes a reactor as a reaction to one event. | A worker is a deployment unit, and a record per event repeats one policy. The loader accepts several consumed events. |
| A reactor enqueues a job and a queue processor does the work | One record: the trigger is the event that causes the enqueue, `actions` and `emits` cover the processor's work, and `implementation` names both modules. A `Reactor` when the attempt state lives in an aggregate or the queue only redelivers. A `ProcessManager` correlated on the job key when the job alone carries an attempt limit, a backoff schedule, or a dead-letter path. Mark the choice `REVIEW`. | A job is not an event, so the processor cannot be a reactor alone. State in an aggregate belongs to the aggregate. |

A consumer's checkpoint, lease, redelivery, and dead-letter table are delivery
infrastructure, like a queue. They do not make a reactor stateful. A `Reactor` has no
retry or dead-letter field, so describe that behaviour in its `description`.

**Inbox and outbox are integration edges, not coordinators.** An outbox publisher, or
a DSL `emit` with its `publisher`, becomes a `ContextMapping` and the closing steps of
a `MessageFlow`, with no coordinator record: publishing delivers an event the model
already has. An inbox consumer, or a DSL `intake`, becomes a mapping and the opening
flow step. The handler behind it gets a `Reactor` only when it issues commands, and
then its trigger is the contract event it received.

**Linking to keiro components.** A coordinator that a DSL node implements gets an
`implementationRef` naming that node, which `mori keiro links` reads.

- `namespace` and `name` are this project's. `kind` is `KeiroRouter`, `KeiroProcess`,
  or `KeiroWorkflow`. `key` is `<service>/<DSL node name>`: the
  `KeiroWorkspace.service`, then the node name (`process HospitalSurge`) and not the
  runtime `name "hospital-surge"`. Copy it from the last segment of the reference in
  `mori keiro show`.
- Link only nodes in a topology you declared in Step 1, and list any link you could
  not make in the report.
- Hand-written coordination has no keiro node. Leave `implementationRef` unset or use
  a `Package` ref to the module's package. Never point it at a keiro kind.
- Always keep the `implementation` text, which carries the spec line and the hole
  module.
- Aggregates have no `implementationRef`. Name
  `mori://<ns>/<project>/keiro/aggregates/<service>/<Name>` in the evidence comment.

### Context mappings and message flows

Cross-context facts come from integration nodes, inbox and outbox modules, and
clients that call another service. Find messaging counterparts in the registry first
(Step 3, item 5). A match there is extracted evidence. `references/mapping.md` covers
the fallbacks, synchronous calls, and the choice of pattern.

- A counterpart with a registered DDD model (`mori ddd search --project <ns>/<name>`)
  is named by its context key plus a typed `upstreamRef`, `downstreamRef`, or
  `participantRefs` entry of kind `DddContext`. One without a model is named by its
  project URI as text (`"mori://shinzui/kotei"`) in the mapping, and is left out of a
  coordinator's `participants`, where an entry that is not a local context key needs
  such a ref. One you cannot identify is named by its topic
  (`"kafka:kotei.forge.webhook.v1"`) and listed in the report. Never guess a context
  key for a project that has no model.
- A mapping with a project-URI endpoint gets a reference mori cannot parse
  (`…/ddd/mappings/mori://…`). That is an open mori bug,
  `mori://shinzui/mori/okf/bug-reports/concepts/BUG-5`. The mapping still loads and
  registers. Keep the URI, which the fix will cover, and list each such mapping in
  the report.
- Write a flow for a chain that passes through a coordinator or crosses a context
  boundary: from an operation or an incoming event, through coordinators, commands,
  and events, to what is published. A command whose event is only published needs no
  flow of its own, because the aggregate has the command and the event and the
  mapping lists what is published. When several chains make the same hops and differ
  only in message names (a removal that mirrors an addition, the same chain for each
  of several aggregates), write one flow and name the others in its `description`.
  Link each coordinator to its flows through its `flows` field.
- `from` and `to` name a context key, an actor, or an external system, so that flows
  read the same across projects. In a single-context service every internal hop
  therefore reads `<context>` → `<context>`. That is expected. Do not put aggregate or
  coordinator keys there. The coordinator behind a hop is recorded by its own `flows`
  field, and the flow's `description` can name it.

### Glossary, collaborators, verification

- `definition` is required, so include a term only when a comment, a doc, or a
  Haddock defines it. Every other candidate goes in the report as a term needing a
  definition. A definition that repeats the name ("Run: a run") is not one.
- `collaborators` come only from CODEOWNERS or docs that name owning teams.
- Set `verification.lastReviewed` to the date with "bootstrapped from keiro-dsl; not
  yet reviewed", and give the sources and the `REVIEW` count in `notes`.

## Step 5: Write mori/ddd.dhall

Start from `references/dhall-examples.md`.

- Import `Ddd`, and `Schema` whenever the model has a `MoriRef`, both at the commit
  and hashes `mori schema pin` prints.
- Use the `Ddd.<Record>::{ … }` completion form. `let` bindings and small helper
  functions for repeated messages and records are fine.
- Start every record with `-- evidence: <file>:<line> (<what it shows>)`, and put
  `-- REVIEW: inferred; <from what>` on the line above every inferred value.
- Above roughly 10 aggregates or 5 coordinators, split the model into fragments under
  `mori/ddd/` as `mori help ddd-decomposition` describes, all on the same pin.
- Repository Dhall is sealed. Use relative imports inside the repository and
  hash-pinned mori-schema URLs, never `env:`, absolute, home-relative, or out-of-root
  imports. `mori help sealed-evaluation` explains a refusal.

## Step 6: Validate, then register with consent

```bash
mori keiro validate --strict
mori ddd contexts
mori ddd aggregates
mori ddd coordination
mori ddd flows
mori ddd glossary
mori validate
mori validate --check-refs
```

Read the output, not the exit codes. Only `mori keiro validate` exits 1 on every
failure.

- A `mori ddd` command exits 0 on a broken model. Output that begins
  `ddd config validation errors:` or `Error parsing ddd config:` is a failure, and
  it names the record and the rule ("Reactor 'x' trigger must appear in consumes").
  Fix the record. Do not drop it to make the error go away.
- Plain `mori validate` does not load the model, so "Configuration is valid." says
  nothing about it.
- `mori validate --check-refs` exits 1 on a broken model, and also on reference
  problems unrelated to your change. Compare its output with the Step 0 baseline.

Until a registration includes these two files, `--check-refs` cannot resolve this
project's own keiro `implementationRef`s and DDD context refs, because they enter the
registry only then. Unresolved refs of that kind are expected. Check again
afterwards.

`mori register` publishes both extensions to the registry. Run it only when the user,
or the run you are part of, has approved it: the draft still carries `REVIEW` markers
and the user may want to read it first. Then check:

```bash
mori keiro show --registry --project <ns>/<name>
mori keiro services --project <ns>/<name>
mori keiro links --project <ns>/<name> --unresolved-only
mori validate --check-refs
mori ddd search --project <ns>/<name>
```

`--project` takes `namespace/name`, not a `mori://` URI. `links --unresolved-only`
must print nothing. An unresolved link almost always has the runtime name in its
`key` where the DSL node name belongs, or names a service `mori/keiro.dhall` does not
declare.

## Step 7: Report

End with a report the user can act on:

1. **Preflight.** Whether the schema pin and the stable id needed work, and what you
   changed.
2. **Keiro extension.** Each declared service with its topology path, schema id,
   staleness, and counts per kind. Which documents you generated and the user must
   commit, and which services you could not declare, with the exact command to run.
3. **Sources read.** Workspace and spec counts, language versions, and the docs and
   modules you consulted.
4. **What was modelled.** The number of records of each DDD kind, what in them was
   extracted and what was evidenced, the number of `REVIEW` markers, and how many
   coordinators carry a keiro `implementationRef`.
5. **Review list.** Every `REVIEW` value, grouped by record, with the evidence that
   would settle it.
6. **Not modelled.** Unread coordination modules, glossary candidates without a
   definition, non-member specs, counterparts you could not identify, coordinators
   left unlinked, and DSL nodes with no DDD home.
7. **Drift**, in merge mode (`references/merge-mode.md`).

## Pitfalls

Check these before you report. Each has been a real mistake.

- A scratch copy of the repository counted as a second service, or one topology
  document declared twice.
- A service judged to have no coordinators because its specs declare none. They are
  in the Haskell, and the README names the ones the scan misses.
- A spec aggregate listed as an `Aggregate` when a hand-written process manager keeps
  it as state.
- One reactor per event for a worker that applies one policy to many events.
- keiro terms in portable fields: awakeable, transducer, hole, `pm:` and `wf:`
  prefixes. Stream names are fine as identifiers in `journal.name` and
  `replayEvidence`.
- A topology document patched by hand or declared while stale, or a `service` that
  is not the document's own.
- An `implementationRef` on hand-written coordination that names a keiro kind.
- A purpose, definition, or subdomain kind with no evidence and no `REVIEW` marker.
- A broken model passed because only exit codes or plain `mori validate` were
  checked.
- An existing file regenerated, or an existing record reworded, in merge mode.
