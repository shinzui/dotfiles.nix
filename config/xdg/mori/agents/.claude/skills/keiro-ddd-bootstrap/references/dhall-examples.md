# Dhall examples

Shapes to copy for Steps 1 and 5 of `../SKILL.md`. Take `<commit>` and every hash
from `mori schema pin`. The names below come from a service called kotei.

## mori/keiro.dhall

```dhall
let Keiro =
      https://raw.githubusercontent.com/shinzui/mori-schema/<commit>/extensions/keiro/package.dhall
        sha256:<keiro hash>

in  Keiro.KeiroModel::{
    , workspaces =
      [ -- generated: keiro-dsl 0.26.0.0 topology of domain/kotei.keiro-workspace (15 member specs)
        Keiro.KeiroWorkspace::{
        , service = "kotei"
        , topology = "domain/kotei.service-topology.json"
        , workspace = Some "domain/kotei.keiro-workspace"
        }
      ]
    }
```

## mori/ddd.dhall

Use relative schema imports (`../schema/extensions/ddd/package.dhall`) only in a
repository that vendors the schema, as `mori://shinzui/mori` does.

```dhall
-- DDD model for kotei, bootstrapped on 2026-12-16 from domain/kotei.keiro-workspace
-- (15 member specs) and README.md, docs/adr/, docs/user/.
-- Every inferred value carries a `-- REVIEW:` comment.
let Ddd =
      https://raw.githubusercontent.com/shinzui/mori-schema/<commit>/extensions/ddd/package.dhall
        sha256:<ddd hash>

let Schema =
      https://raw.githubusercontent.com/shinzui/mori-schema/<commit>/package.dhall
        sha256:<main schema hash>

let event = \(message : Text) -> Ddd.CoordinationMessage::{ message, kind = Ddd.MessageKind.Event }

let command = \(message : Text) -> Ddd.CoordinationMessage::{ message, kind = Ddd.MessageKind.Command }

let koteiContext =
      Schema.MoriRef::{
      , namespace = "shinzui"
      , name = "kotei"
      , kind = Some Schema.MoriArtifactKind.DddContext
      , key = Some "kotei"
      }

in  Ddd.DddModel::{
    , -- REVIEW: inferred; README.md:3 says "continuous delivery for forge changes"
      domain = Some "Continuous Delivery"
    , subdomains =
      [ -- evidence: README.md:3 (describes one model, so one subdomain)
        Ddd.Subdomain::{
        , key = "delivery-automation"
        , name = "Delivery Automation"
        , -- REVIEW: inferred; no doc classifies the subdomain
          kind = Ddd.SubdomainKind.Core
        }
      ]
    , contexts =
      [ -- evidence: domain/kotei.keiro-workspace:1 (service kotei); README.md:3 (purpose)
        Ddd.BoundedContext::{
        , key = "kotei"
        , name = "Kotei"
        , purpose = Some "Run pipelines, execute rules, and roll out deployments for forge changes."
        , subdomain = Some "delivery-automation"
        }
      ]
    , aggregates =
      [ -- evidence: domain/action-run.keiro:21 (aggregate ActionRun)
        -- keiro: mori://shinzui/kotei/keiro/aggregates/kotei/ActionRun
        Ddd.Aggregate::{
        , key = "action-run"
        , name = "Action Run"
        , context = Some "kotei"
        , contextRef = Some koteiContext
        , commands = [ "CreateActionRun", "StartActionRun", "CompleteActionRun", "FailActionRun" ]
        , events = [ "ActionRunCreated", "ActionRunStarted", "ActionRunSucceeded", "ActionRunFailed" ]
        , invariants =
          [ -- domain/action-run.keiro:44 (transition Pending → Running only)
            "An action run can only be started while it is pending."
          , -- docs/user/action-runs.md:57 ("Finished runs are immutable")
            "A succeeded or failed action run accepts no further commands."
          ]
        }
      ]
    , processManagers =
      [ -- evidence: domain/action-run.keiro:76 (process ActionSchedule, saga ActionScheduleSaga)
        Ddd.ProcessManager::{
        , key = "action-schedule"
        , name = "Action schedule"
        , context = "kotei"
        , durableState = [ "actionRunId", "tickAt", "timerId", "lifecycle: Waiting → Scheduled → Fired" ]
        , correlationKeys = [ "actionRunId" ]
        , correlationRule = "One instance per action run id"
        , -- REVIEW: inferred; the spec is Language 5 and does not state the boundary
          transactionBoundary = "The saga advance and its dispatch and schedule intents commit in one append"
        , idempotencyStrategy = "Deterministic command ids from process name, correlation id, source event id and emit index"
        , retryPolicy = "Failed dispatches are retried; timer delivery is retried up to 5 attempts"
        , deadLetterPolicy = "Halts on rejected or poison input; exhausted timers dead-letter to kotei.action_schedule.timer_exhausted"
        , -- REVIEW: inferred; no repair procedure in the specs or docs
          repairProcedure = "An operator resumes the halted process after correcting the input"
        , replayEvidence = "Instance state is rebuilt from the actionSchedule saga stream"
        , consumes = [ event "ActionScheduleInput" ]
        , emits = [ command "CreateActionRun" ]
        , timers =
          [ Ddd.CoordinationTimer::{
            , key = "action-schedule-follow-up"
            , name = "Action schedule follow-up"
            , deadline = "5 minutes after the observed tick"
            , emits = command "MarkActionScheduleTimerFired"
            }
          ]
        , implementation = Some "keiro-dsl process ActionSchedule (domain/action-run.keiro:76); Kotei.ActionSchedule.ProcessHoles"
        , implementationRef = Some Schema.MoriRef::{
          , namespace = "shinzui"
          , name = "kotei"
          , kind = Some Schema.MoriArtifactKind.KeiroProcess
          , key = Some "kotei/ActionSchedule"
          }
        , flows = [ "scheduled-action-run" ]
        }
      ]
    , reactors =
      [ -- evidence: kotei-workers/src/Kotei/Forge/WebhookWorker.hs:38 (hand-written handler;
        -- no DSL node, so no keiro implementationRef)
        Ddd.Reactor::{
        , key = "forge-webhook-intake"
        , name = "Forge webhook intake"
        , context = "kotei"
        , trigger = event "ForgeChangePushed"
        , consumes = [ event "ForgeChangePushed" ]
        , emits = [ command "CreateActionRun" ]
        , actions = [ "Create one action run for each rule that matches the pushed change" ]
        , idempotencyStrategy = "The action run id is derived from the change id and the rule, so a redelivered event creates nothing new"
        , implementation = Some "Kotei.Forge.WebhookWorker"
        , flows = [ "scheduled-action-run" ]
        }
      ]
    , mappings =
      [ -- evidence: domain/forge.keiro:12 (intake ForgeEvents, topic forge.change.v1);
        -- producer from `mori keiro participants --topic forge.change.v1`
        Ddd.ContextMapping::{
        , upstream = "mori://shinzui/forge"
        , downstream = "kotei"
        , -- REVIEW: inferred; the intake handler dispatches the event's fields unchanged
          pattern = Ddd.RelationshipPattern.Conformist
        , notes = Some "Contract ForgeEvents on topic forge.change.v1"
        }
      ]
    , flows =
      [ -- evidence: domain/forge.keiro:12 (intake), kotei-workers/src/Kotei/Forge/WebhookWorker.hs:38
        -- (reactor), domain/action-run.keiro:21 (aggregate)
        Ddd.MessageFlow::{
        , key = "scheduled-action-run"
        , name = "A pushed change becomes a scheduled action run"
        , steps =
          [ Ddd.FlowStep::{ order = 1, message = "ForgeChangePushed", kind = Ddd.MessageKind.Event, from = "mori://shinzui/forge", to = "kotei" }
          , Ddd.FlowStep::{ order = 2, message = "CreateActionRun", kind = Ddd.MessageKind.Command, from = "kotei", to = "kotei" }
          , Ddd.FlowStep::{ order = 3, message = "ActionRunCreated", kind = Ddd.MessageKind.Event, from = "kotei", to = "kotei" }
          ]
        }
      ]
    , verification = Some Ddd.Verification::{
      , lastReviewed = Some "2026-12-16 (bootstrapped from keiro-dsl; not yet reviewed)"
      , notes = Some "1 context, 1 aggregate, 1 process manager, 1 reactor, 1 mapping, 1 flow; 5 REVIEW markers. Sources: domain/kotei.keiro-workspace, README.md, docs/user/."
      }
    }
```

## Typed companions

A companion names the same thing as its text sibling. An aggregate's `contextRef`
(`koteiContext` above) must target this project. A mapping endpoint may target another
registered project that has a DDD model:

```dhall
, upstream = "forge"
, upstreamRef = Some Schema.MoriRef::{
  , namespace = "shinzui"
  , name = "forge"
  , kind = Some Schema.MoriArtifactKind.DddContext
  , key = Some "forge"
  }
```

## Decomposed layout

A large model keeps `mori/ddd.dhall` as an entry point and imports fragments, as
`mori help ddd-decomposition` describes. Mori does not merge a `mori/ddd/` directory
by itself, so the entry point has to import each fragment.

```text
mori/ddd.dhall                       entry point: domain, subdomains, contexts, verification
mori/ddd/<concept>-aggregates.dhall  a list of aggregates
mori/ddd/coordination.dhall          { reactors, processManagers, durableWorkflows }
mori/ddd/mappings.dhall
mori/ddd/flows.dhall
mori/ddd/glossary.dhall
```

```dhall
let Coordination = ./ddd/coordination.dhall

in  Ddd.DddModel::{
    , aggregates = ./ddd/run-aggregates.dhall # ./ddd/deploy-aggregates.dhall
    , reactors = Coordination.reactors
    , processManagers = Coordination.processManagers
    , flows = ./ddd/flows.dhall
    }
```
