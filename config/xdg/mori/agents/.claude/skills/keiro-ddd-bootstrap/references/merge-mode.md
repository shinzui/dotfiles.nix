# Merge mode: a file that already exists

Read this when `mori/keiro.dhall`, `mori/ddd.dhall`, or `mori/ddd/` exists before you
start. In merge mode you add and report. You do not rewrite or delete.

## mori/keiro.dhall

- Keep every existing `KeiroWorkspace` entry, with its paths and description.
- Add an entry for each keiro service that has none.
- Report an entry whose document is stale or missing, or whose `service` no longer
  matches the document. Regenerate a stale document only with the user's agreement,
  using the command that produced it. Never repoint an entry at a different file to
  make validation pass.
- Ask before removing an entry. Removing one removes that service's components from
  the registry and breaks every `implementationRef` that names them.

## mori/ddd.dhall

- Keep every existing record, key, description, purpose, invariant, mapping, flow, and
  glossary definition, in its existing wording.
- Add records for DSL nodes that have no counterpart. Match on key, or on the
  kebab-case name (`Run` matches `run`).
- Complete list fields where the specs have more: append missing `commands` and
  `events`, keeping the existing order.
- Add a keiro `implementationRef` to an existing coordinator only when it has none and
  a DSL node clearly implements it. If it already carries another ref (a `Package` ref,
  for example), leave it and report the candidate.
- Grade and comment only what you add. Do not add `REVIEW:` markers to existing
  values.
- Keep the existing layout (single file or decomposed) and its import style.

## Drift: report it, do not fix it

Report each of these and ask before changing or deleting anything:

- commands or events in the model that no longer exist in the specs, which usually
  means a rename or a removal
- aggregates in the model with no spec. They may be planned or hand-written:
  `mori://shinzui/keiei` lists planned aggregates on purpose.
- spec aggregates that are process-manager state but are modelled as aggregates
- coordinators whose DDD kind contradicts the decision ladder for what the code does
- existing values that the evidence you read contradicts
