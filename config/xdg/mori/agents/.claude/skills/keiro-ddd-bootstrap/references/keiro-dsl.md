# keiro-dsl: files, inventory fields, toolchain

Lookup detail for Steps 1 and 2 of `../SKILL.md`. The rules are there; this file does
not repeat them.

## Where the DSL lives

| File | Role |
|------|------|
| `domain/<service>.keiro-workspace` | Manifest, usually under `domain/`. Its `service`, `layout`, `runtime-package`, and `spec <path>` lines define the service. |
| `*.keiro` | One spec: an optional preamble (`language keiro-dsl N`, `context <ns>`, `module <Root>`, `layout …`) followed by column-0 nodes. |

Files that no manifest lists are typically scratch copies under `.tmp/` or `.dev/`,
sketches such as `kdsl/*.keiro`, plan spikes under `docs/`, fixtures, and backups.
With no manifest at all (for example a `services/<svc>/spec/` layout), the inventory
reads every `.keiro` file outside the excluded directories, one service per directory.

## The inventory script

`scripts/keiro_inventory.py` is a line-oriented reader that relies on column-0 layout.
It is not the keiro-dsl parser. Inside a git work tree it reads only files git tracks
or would track, so ignored build and scratch copies of the repository are not counted
as more services.

More flags than SKILL.md shows:

```bash
python3 <skill-dir>/scripts/keiro_inventory.py --workspace domain/svc.keiro-workspace   # one manifest
python3 <skill-dir>/scripts/keiro_inventory.py . --only a.keiro --only b.keiro          # several specs
python3 <skill-dir>/scripts/keiro_inventory.py . --no-haskell                           # skip the Haskell scan
```

`--only` still reads the whole service, so `isSaga` and `isHandWrittenSaga` stay
correct. `--spec a.keiro` reads just that file, so a saga whose process lives in
another spec is not recognised. Prefer `--only`.

### JSON fields

Top level: `root`, `workspaces`, `topologyDocuments`, `specs`, `haskellCoordination`,
`holeModules`, `notes`.

Each spec has `path`, `language`, `context`, `module`, and `headerDoc` (the comment
above the preamble). Every node carries its `line` and `doc`, the comment block
directly above it.

- **aggregates:** `states` (initial first), `terminalStates` (marked `!`),
  `registers`, `commands`, `events` (with `lifecycle` `retiring`/`deprecated` and
  `version`), `domainOutcomes`, and `transitions`. A transition has `from`, `command`,
  `guard`, `guardKind`, `outcome`, `emits`, `to`, `implementationHole`, and `note` (the
  comment above it). Also `businessGuards`, `rejections`, `isSaga`,
  `handWrittenProcessManagers`, and `isHandWrittenSaga`.
- **processes:** `runtimeName`, `inputs`, `correlate`, `saga`, `sagaCategory`,
  `target`, `handlers` (`on`, `advances`, `dispatches`, `schedules`, `cancels`,
  `guards`), and `timers` (`fireAt`, `fires`, `deadLetter`).
- **routers:** `runtimeName`, `input`, `key`, `resolve`, `target`, `dispatches`.
- **workflows:** `runtimeName`, `input`, `output`, `id`, `steps`, `awaits`, `sleeps`,
  `children`, `patches`, `continueAsNew`.
- **operations:** `kind` (`command`, `query`, `signal`, `run`) and `subject`.
- **contracts:** `schemaVersion`, `topics` (alias → literal topic name), `events`.
  **intakes:** `contract`, `topic`, `accepts`. **emits:** `contract`, `topic`,
  `source`, `key`, `maps` (state → contract event). **publishers:** `emit`, `ordering`.
- **workqueues, dispatches, readmodels, catalog:** names and a few keys.
- **ids, enums (with `constructors`), rules, mapped:** vocabulary.
- **unknown:** top-level lines the reader did not recognise.

Outside the specs:

- `topologyDocuments`: each committed service-topology document, found by its `schema`
  field in JSON files whose name contains "topology", outside test and fixture
  directories. Each has `path`, `schema`, `service`, `generatorVersion`, `source` (the
  manifest it was generated from), `members` (a count), `sha256`, and `identicalTo`
  (other paths with the same bytes).
- `haskellCoordination`: non-generated, non-test Haskell modules, each with `path`
  and `kinds`. The kinds come from imports: `process-manager`, `router`, `workflow`,
  `timer`, `queue`, `inbox`, `outbox` (the matching `Keiro.*` modules) and
  `subscription` (an import under `Kiroku.Store.Subscription` or `Shibuya.Adapter`,
  which a hand-written consumer of the event log usually has, and so do checkpoint
  and telemetry helpers). A fixture or a helper can appear under any kind. Each
  module also has `generatedImports` (the generated modules it imports, keyed by the
  aggregate or process that owns them; a service-level module such as a projection
  catalog appears under a namespace segment, and shared structural types are left
  out) and `streamCategories` (category literals it passes to `categoryUnsafe` or
  `CategoryName`).
- `holeModules`: every `Holes.hs`, `BehaviorHoles.hs`, and `ProcessHoles.hs`.
- `notes`: non-member specs and members missing on disk.

### How `isHandWrittenSaga` is decided

It is true when no DSL process names the aggregate and a hand-written
`Keiro.ProcessManager` module imports the aggregate's generated `Transducer`. A module
that assembles a stream itself is normally the stream's owner, while a module that
only dispatches commands to an aggregate reaches it through `EventStream`. The flag is
a strong hint and not a proof. `handWrittenProcessManagers` lists every process
manager module that imports any of the aggregate's generated modules, including the
weaker cases where the flag stays false because the aggregate is the manager's target.

## Language versions

| Preamble | Meaning for extraction |
|----------|------------------------|
| none | Legacy unversioned (effective 1). |
| `language keiro-dsl 5` | May declare `domain-outcomes` and `outcome rejected E.X` / `no-op E.X` on transitions. |
| `language keiro-dsl 6` | A process may carry `reactions version N` with `on X when <guard> … otherwise no-action`, `schedule … once`, and `cancel`. |

## The topology document

A JSON file generated by keiro-dsl, which owns the format
(`mori://shinzui/keiro/okf/user-documentation/concepts/DOC-35`): `schema` is
`keiro-dsl/service-topology/<N>`,
`service` names the service, `members[]` lists each spec's `path` and `sha256`, and
`generator.version` is the keiro-dsl that wrote it. Common locations are
`domain/<svc>.service-topology.json`, `domain/<svc>.topology.json`,
`docs/contracts/<svc>-topology.json`, and `<pkg>/data/<svc>.topology.json`.

- `keiro-dsl topology <workspace> --check <document>` prints nothing and exits 1,
  naming the stale member, when the document differs from a regeneration.
- `keiro-dsl scaffold … --topology-out FILE` writes the document as part of a
  scaffold run.
- mori 8.0.0.0 accepts schema ids `/1` and `/2`, while keiro-dsl 0.27.0.0 and later
  can also emit `/3`.

## Running keiro-dsl

keiro-dsl usually runs only inside the keiro nix dev shell, or from a binary a project
keeps under `.bin/` or `.dev/bin/`. `mori registry show shinzui/keiro --full` gives the
keiro checkout path. A binary from another checkout works on this project's specs.
When it runs, it is ground truth for the inventory:

```bash
keiro-dsl check domain/<svc>.keiro-workspace --emit                        # merged canonical service
keiro-dsl behavior-obligations domain/<svc>.keiro-workspace --format=json  # state × command matrix
```

Outside the dev shell the cabal plan usually fails to resolve. Do not spend time
fixing the build: the inventory script is enough for extraction.
