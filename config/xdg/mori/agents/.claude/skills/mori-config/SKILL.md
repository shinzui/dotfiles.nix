---
name: mori-config
version: "0.9.0"
description: >
  Help author, validate, and edit mori.dhall project configuration files. Covers project
  identity, packages, dependencies, repositories, documentation, skills, and subagents.
  TRIGGER when: user wants to create, edit, or understand their mori.dhall config.
argument-hint: [create|edit|validate]
user-invocable: true
---

# Mori Config Skill

You are helping the user author, edit, and validate a `mori.dhall` project configuration
for the mori project identity system.


## What mori.dhall does

Every mori-managed project has a `mori.dhall` at its root. It declares the project's
identity: name, namespace, language, packages, dependencies, documentation, and optional
AI agent configuration. This config is the source of truth for `mori show`, `mori register`,
dependency resolution, and automation.


## Getting the schema reference

Always use these commands to get the current schema — do NOT guess at field names or types:

```bash
mori schema print                      # Full schema type reference
mori schema print --category types     # Union types only
mori schema print --category records   # Record types only
mori help schema-records               # Annotated record type reference
mori help schema-types                 # Annotated union type reference
mori help project-config               # Root Project type reference
mori help schema-modification          # Guidance on editing mori.dhall
```


## Minimal valid config

```dhall
let Schema =
      https://raw.githubusercontent.com/shinzui/mori-schema/<commit>/package.dhall
        sha256:<hash>

in  Schema.Project::{
    , project = Schema.ProjectIdentity::{
      , namespace = "myorg"
      , name = "my-project"
      , type = Schema.PackageType.Application
      , language = Schema.Language.Haskell
      , lifecycle = Schema.Lifecycle.Active
      }
    }
```

The `Schema.Project::{ ... }` and `Schema.ProjectIdentity::{ ... }` syntax
uses Dhall defaults — only override fields you need. Every list-valued
field on `Schema.Project` (`repos`, `packages`, `bundles`, `dependencies`,
`dependencyRefs`, `apis`, `agents`, `skills`, `subagents`, `standards`,
`standardRefs`, `docs`, `templates`) defaults to empty, so omit the lines
you do not need.


## Key sections

### Project identity

The identity block is the inner `project = Schema.ProjectIdentity::{ … }`
field on `Schema.Project`. Required Input fields are `name`, `namespace`,
`type`, `language`, `lifecycle`; everything else has a default.

```dhall
, project = Schema.ProjectIdentity::{
  , namespace   = "myorg"                       -- organizational grouping
  , name        = "my-project"                  -- project name (unique within namespace)
  , type        = Schema.PackageType.Library    -- Library, Application, Service, Tool, etc.
  , language    = Schema.Language.Haskell       -- primary language
  , lifecycle   = Schema.Lifecycle.Active       -- Active, Deprecated, Experimental, Archived
  , description = Some "What this project does" -- optional; omit to use the default `None Text`
  }
```

#### Stable IDs, renames, and aliases

`namespace/name` is the canonical identity and it may change.
`stableId` is an opaque identity that survives a rename, so
`mori register` updates the existing registry row instead of creating a
second one. Mint it rather than inventing one — letters, digits, and `_`
only:

```console
mori identity mint --write   # inserts stableId into mori.dhall
mori validate
mori identity show           # manifest, repository, and registry identities
```

`--write` only edits the standard `Schema.ProjectIdentity::{ … }`
completion form; if it cannot find that form unambiguously it prints the
line for a manual edit and changes nothing. Re-running when `stableId`
already exists is a no-op.

To rename, change `namespace` or `name` and keep the same `stableId`,
then `mori register`. Mori records the previous canonical identity as an
alias automatically. Declare older identities explicitly when they
predate the stable ID:

```dhall
, aliases = [ Schema.ProjectAlias::{ namespace = "old-org", name = "old-name" } ]
```

Both alias fields are required. References through an alias keep
resolving; `mori validate --check-refs` reports them as warnings naming
the current canonical identity.

#### Deprecation

A `Deprecated` lifecycle can carry migration guidance. Both fields are
optional:

```dhall
, lifecycle   = Schema.Lifecycle.Deprecated
, deprecation = Some Schema.Deprecation::{
  , alternative = Some "myorg/my-project-v2"
  , details     = Some "Merged into v2; see its migration guide."
  }
```

See `mori help project-identity` for the full model.

### Repos

```dhall
, repos =
    [ Schema.Repo::{
      , name = "my-project"
      , github = Some "myorg/my-project"
      , localPath = Some "/path/to/local/checkout"
      }
    ]
```

### Packages

`Schema.Package` requires `name`, `type`, `language` on its Input. Every
other field (including `dependencies`, `docs`, `config`, `visibility`)
has a default.

```dhall
, packages =
    [ Schema.Package::{
      , name = "my-lib"
      , type = Schema.PackageType.Library
      , language = Schema.Language.Haskell
      , path = Some "my-lib/"
      }
    , Schema.Package::{
      , name = "my-cli"
      , type = Schema.PackageType.Executable
      , language = Schema.Language.Haskell
      , path = Some "my-cli/"
      }
    ]
```

### Dependencies

`Project.dependencies` is a `List Text` — dependencies resolved by
name via the local registry:

```dhall
, dependencies = [ "hasql", "effectful", "streamly" ]
```

A name resolves to a project and, when the name identifies one, to a
specific **package** inside it. A bare name that matches packages in
exactly one project resolves to that package; `namespace/name:package`
says so explicitly and fails loudly when the target declares no such
package. Keep that grain — collapsing several packages of one project
into a single project-grained entry is what makes
`mori registry dependents 'ns/name:pkg'` answer about everyone instead
of the right subset. `mori deps explain <name>` prints which rule fired.

A bare name matching more than one registered project is an error, not a
coin flip: qualify it as `namespace/name`.

For fine-grained control over a single dependency (local augmentation,
path overrides, scope, version constraints), declare it on a `Package`
using the `Schema.Dependency` union type's `WithAugmentation`
constructor:

```dhall
, packages =
    [ Schema.Package::{
      , name = "my-lib"
      , type = Schema.PackageType.Library
      , language = Schema.Language.Haskell
      , dependencies =
          [ Schema.Dependency.ByName "effectful"
          , Schema.Dependency.WithAugmentation
              { name = "hasql"
              , extraDocs = [] : List Schema.DocRef.Type
              , localPathOverride = None Text
              , kind = Some Schema.DependencyKind.ThirdParty
              , source = Some Schema.DependencySource.Hackage
              , scope = Some Schema.DependencyScope.Regular
              , versionConstraint = Some ">=2.2 && <2.3"
              }
          ]
      }
    ]
```

`WithAugmentation` is a union alternative, not a `::{ … }` bundle — it has
no defaults, so **all seven fields are mandatory**. Write
`versionConstraint = None Text` when there is no bound. A config written
against the older five- or six-field shape no longer type-checks.

A `versionConstraint` is opaque to mori: it validates only that the value
is non-blank and single-line, then stores and displays it. Mori never
parses a range or picks a version, so copy the ecosystem's own syntax
verbatim (`>=2.2 && <2.3`, `^18.2`) rather than normalizing it.

Use `mori registry list` to find registered dependencies.

### Typed references

Fields that name another project have typed `MoriRef` companions
alongside the older text form. Singular fields take the suffix `Ref`,
list fields `Refs`:

```dhall
, dependencies = [ "hasql" ]
, dependencyRefs =
    [ Schema.MoriRef::{ namespace = "shinzui", name = "hasql" } ]
```

A `dependencyRef` may also name one **package** of the target project —
the only kind accepted there:

```dhall
, dependencyRefs =
    [ Schema.MoriRef::{
      , namespace = "acme"
      , name = "auth-service"
      , kind = Some Schema.MoriArtifactKind.Package
      , key = Some "auth-core"
      }
    ]
```

`standardRefs` must stay project-root refs, so `kind` and `key` keep
their `None` defaults there.

The same pattern covers `standardRefs`, `Api.ownerRef`,
`ApiDependency.packageRef`, `ApiSource.projectRef`, tech-radar
`projectRef`, and the DDD link companions (`subdomainRef`, `contextRef`,
`upstreamRef`, `downstreamRef`). DDD companions use the corresponding
`DddSubdomain` or `DddContext` kind and must target the declaring
project. When both a companion and its untyped sibling are present they
must agree, or validation fails.

Canonical-string surfaces such as `DocLocation.Canonical` and tech-radar
`project` accept only a full `mori://` URI. Prefer the typed arm
(`DocLocation.CanonicalRef`) when no nested sub-key is needed.

A `Fork` or `Vendored` project can also name what it tracks:

```dhall
, project = Schema.ProjectIdentity::{
  , name = "hasql"
  , namespace = "acme"
  , type = Schema.PackageType.Library
  , language = Schema.Language.Haskell
  , lifecycle = Schema.Lifecycle.Active
  , origin = Schema.Origin.Vendored
  , upstream = Some Schema.MoriRef::{ namespace = "shinzui", name = "hasql" }
  }
```

`Repo.upstream` does the same per repository when one project vendors
several sources. An `upstream` on an `Own` or `ThirdParty` project is
kept but warns — it is meaningful only for `Fork` and `Vendored`. An
upstream that is not registered locally warns rather than failing
`mori validate --check-refs`, since it may live outside this registry.

### Documentation

```dhall
, docs =
    [ Schema.DocRef::{
      , key = "api-reference"
      , kind = Schema.DocKind.Reference
      , audience = Schema.DocAudience.User
      , description = Some "Main API reference"
      , location = Schema.DocLocation.Url "https://docs.example.com/api"
      }
    ]
```

### OKF knowledge bundles (optional)

`okfBundles` declares directories of OKF Markdown concepts this project
owns. It is unrelated to `bundles` (which groups packages) — do not
conflate them. Registration catalogs each bundle, indexes its concepts,
and makes them addressable as `mori://<ns>/<project>/okf/<bundle>`.

```dhall
, okfBundles =
    [ Schema.OkfBundle::{
      , name        = "team-knowledge"
      , path        = "knowledge/team"
      , okfVersion  = "0.1"
      , description = Some "Shared team knowledge bundle"
      }
    ]
```

`name`, `path`, and `okfVersion` are the required Input fields. A bundle
may name a governing profile two ways. The legacy `profile` field takes a
raw URL or path; the typed `profileBinding` takes either
`Schema.ProfileBinding.Local "<path>"` or
`Schema.ProfileBinding.Published Schema.PinnedImport::{ … }`, and wins
when both are present:

```dhall
, profileBinding = Some
    ( Schema.ProfileBinding.Published
        Schema.PinnedImport::{
        , publisher    = "shinzui/okf-profiles"
        , publisherRef = Some Schema.MoriRef::{ namespace = "shinzui", name = "okf-profiles" }
        , export       = Some "documentation.teamKnowledge"
        , version      = Some "v1.0.0"
        , pin          = Some "sha256:…"
        }
    )
```

`PinnedImport` requires only `publisher`; everything else defaults. Profile
validation is advisory and never fails registration.

A project that *publishes* profiles declares them at the root, not inside
a bundle. Names must match `[a-z][a-z0-9-]*`:

```dhall
, profiles =
    [ Schema.OkfProfile::{
      , name    = "architecture-decisions"
      , export  = "documentation.architectureDecisions"
      , version = Some "v1.0.0"
      }
    ]
```

Run `mori help okf` for discovery commands and the addressing rules.

### Platform transition bundles

For cross-project responsibility movements, use the released `coordination.transitions` profile
from `mori://shinzui/okf-profiles` and its `adopt-transitions` blueprint. Register a normal
`Schema.OkfBundle` named `transitions`, pinning the descriptor to a release and semantic hash.
Each `Transition` concept has a coordinator-owned `TR-N` handle, predecessors with independent
retirement dispositions, known or pending successors, duties, environments and requirement owners.

Run both strict `okf validate --profile PROFILE --strict BUNDLE` and
`mori transitions validate --path PROJECT`; registration's profile checks remain advisory.
Refresh declared intent with `mori observe --path PROJECT`. Evidence belongs in immutable
`mori transitions import-observation FILE` envelopes, separately attributed as declared,
source-observed, runtime-observed or owner-accepted. Never invent production measurements,
complete inventories or acceptance from an empty dependency query or a completed plan.

Use `mori transitions retirement --project NAMESPACE/NAME --output review.json` and
`mori transitions diff review.json --live` to inspect duties, freshness and named owner actions.
The live diff inherits the capture scope unless selectors are supplied. `mori help transitions`
is the authoring and evidence contract; readiness authorizes no retirement or lifecycle change.

### Skills and subagents (optional)

```dhall
, skills =
    [ Schema.Skill::{
      , name = "my-skill"
      , description = "What this skill does"
      }
    ]
, subagents =
    [ Schema.Subagent::{
      , name = "test-runner"
      , description = "Runs project tests"
      , provider = Some "claude-code"
      , model = Some "sonnet"
      }
    ]
```

### Extensions

Mori supports per-project extension config files alongside
`mori.dhall`:

- `mori/tech-radar.dhall` — technology recommendations per
  language/category. Use the `TechRadar.TechRadar::{
  recommendations = [ TechRadar.Recommendation::{ … } ] }` idiom.
  Run `mori help extensions` for the template.
- `mori/cookbook.dhall` — classified code examples, patterns, and
  guides. Use `Cookbook.CookbookCatalog::{ entries =
  [ Cookbook.CookbookEntry::{ … } ] }`. The `cookbook-config` skill
  (`mori kit install cookbook-config`) has the full schema and a
  complete example. `mori help cookbook` shows the same.

`mori schema migrate` handles **one file per invocation**; `--file` selects it and
defaults to `mori.dhall`. To migrate an extension file, point it there explicitly:

```bash
mori schema migrate --apply --file mori/tech-radar.dhall
```

`--file` says *which* file; the *kind* is still inferred from the filename. Only
`mori.automation.dhall` is inferred as an automation config, so a named automation
registered under another name is treated as an ordinary project config and its
`AutomationFile` migrations silently never run — the command reports nothing
pending. Say the kind explicitly for those:

```bash
mori schema migrate --apply --kind automation --file automation/release.dhall
```

`automation` is the only supported `--kind` value. Do not pass it for `mori.dhall`
or the `mori/<extension>.dhall` files; their inference is correct already.

`mori registry upgrade-schema` is the sweep that walks every registered local
project *and* its extension files in one pass.


## How to help the user

**Creating a new config:**
1. Run `mori init` to create the skeleton
2. Ask about project identity (name, namespace, language, type)
3. Ask about packages the project publishes
4. Check `mori registry list` for available dependencies
5. Fill in repositories, docs, and optional sections
6. Validate: `mori validate`
7. Register: `mori register`

**Editing an existing config:**
1. Read the current `mori.dhall`
2. Run `mori schema print` for the schema reference
3. Make the requested changes using correct Dhall syntax
4. Validate: `mori validate`

**Common validation errors:**
- Missing required fields → check `mori help schema-records` for required vs optional
- Wrong enum value → check `mori help schema-types` for valid constructors
- Dependency not found → check `mori registry list` and ensure the dep is registered
- `unknown-package` → a `project:package` name whose target declares no such package.
  Mori lists the packages it does declare; fix the name, or add the missing `Package`
  entry to the target's own `mori.dhall`
- `ambiguous-project` / `ambiguous-package` → a bare name matched more than one
  registered project. Qualify it as `namespace/name`
- A typed companion disagrees with its untyped sibling → make the two name the same
  thing, or drop one
- Schema version mismatch → run `mori schema upgrade` to update the schema import

**Dhall syntax tips:**
- `=` for record fields, `,` to separate them
- `//` for record merge (override defaults)
- `Some value` for optional present, `None Type` for optional absent
- `Schema.Type::{ field = value }` uses defaults for unspecified fields
- Enums: `Schema.Language.Haskell`, `Schema.PackageType.Library`, etc.

## Repository Dhall import boundary

Repository-controlled Dhall is sealed. Use relative imports that stay inside the evaluation
root, embedded mori-schema URLs, installed extension schema URLs, or other URLs with a Dhall
sha256 pin. Do not introduce env:, absolute, home-relative, out-of-root, missing, or custom-header
imports. Symbolic links must also stay inside the root. Run `mori validate` after edits and use
`mori help sealed-evaluation` to repair a refusal. Hash-pinned external imports can fetch on a
cache miss; the operator's own user config is outside this repository policy.

Observed projects refresh automatically with the daemon; use `mori help registry-refresh`
and `mori registry freshness` to diagnose stale registrations.


## Shared registries and local checkouts

A `mori://` reference identifies an artifact; it does not select a registry server.
Use the configured registry and do not assume a catalog entry means its checkout exists.
`mori registry identity show` identifies a local registry; `mori help registry-access`
explains personal tokens and registry, namespace or project grants. `mori registry push`
publishes portable checkout snapshots to a shared registry; own and fork projects need
stable IDs (`mori identity mint --write`) before crossing registries. Publishing requires
an operator token or a principal with the appropriate `publish` grant; it does not grant
permission to administer identities or access controls.

On a read-only teammate machine, use `mori-lite sync`, `mori-lite search`, and
`mori-lite agent context <namespace/name>`. `mori-lite clone` obtains a missing checkout;
`mori-lite path` resolves files only after a checkout is bound. Read the cloned source
before making API claims. Grant changes replace the client's cache on sync; a project
renamed out of a granted namespace currently needs `mori-lite sync --full` to evict it.


Documentation discovery is explicit: declare an OKF bundle with
`Schema.OkfBundle::{ name = "guides", path = "docs", okfVersion = "0.2", isDocumentation = True }`
when it should appear in `mori registry docs`. The default is `False`; all bundles
remain discoverable through `mori registry bundles`. Use the completion form so
future defaulted fields remain compatible.
