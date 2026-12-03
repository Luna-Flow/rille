# rille skill

An operational contract for using `rille` as an LLM tool: decision graphs,
scoped static analysis, bounded candidate queries and local semantic evidence
over MoonBit repositories.

`SKILL.md` is the operating handbook. `references/` holds the procedures and the
facts they cite.

## Policies

Four example policies ship. Replace the absolute paths before use. Every
policy turns off capabilities it does not name: no network, environment or
process access.

| Policy | Reads | Writes | For |
| --- | --- | --- | --- |
| `policy.readonly.example.json` | the module | — | `inventory`, stdout `scan`, `graph`, `audit`, `parse` |
| `policy.artifact.example.json` | the module and the analysis directory | the analysis directory | `scan --out <dir>` |
| `policy.query.example.json` | the analysis directory | — | `findings`, `inspect`, `validate`, `obligations`, `coverage` |
| `policy.ledger.example.json` | the analysis directory, the ledger and named inputs | the ledger | every `ledger` command |

The `query` policy deliberately does **not** grant write access: querying a
dataset is read-only. The `artifact` policy grants write access only to the
analysis directory, never to the module. `ledger validate --module` also needs
read access to the module.

## Invocation

The published `@0.0.4` runs through `moonx` and has only the 0.0.4 commands:

```bash
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 \
  <command> [args...]
```

The procedures need the unreleased v0.0.5 commands (`coverage`,
`obligations`, `ledger`, compact findings): run a pinned local build of this
branch, under a policy with `moonrun --policy`, as
`references/commands.md` ("Running the pinned build") describes. A local
build still prints `rille 0.0.4` from `rille version`; record the source
revision.

## Layout

- `SKILL.md` — the operating handbook: pre-flight, routing by symptom, gates
  G0–G6, hard stops and the output contract.
- `references/procedures/` — P01 (scope and recovery), P02 (probes) and
  P10–P70, one per task.
- `references/` — facts and schemas the procedures cite: commands, evidence,
  transformations, claims, coverage, troubleshooting, triage, verification,
  workflow and negative examples.
- `examples/procedures/` — runnable probe modules for P10–P70;
  `examples/verification/` — the oracle fixture; `examples/ledger-session.md` —
  a ledger transcript.
