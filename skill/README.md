# rille skill

An operational contract for using `rille` as an LLM tool: decision graphs,
scoped static analysis, bounded candidate queries and local semantic evidence
over MoonBit repositories.

`SKILL.md` is the operating handbook. `references/` holds the procedures and the
facts they cite.

## Policies

Five example policies ship, one per `rille_run` class
(`references/commands.md`, "Policies"). Replace the absolute paths before use.
Every policy turns off capabilities it does not name: no network, environment
or process access.

| Class | Policy | Reads | Writes | For |
| --- | --- | --- | --- | --- |
| `readonly` | `policy.readonly.example.json` | the module | — | `inventory`, stdout `scan`, `graph`, `audit`, `parse` |
| `artifact` | `policy.artifact.example.json` | the module and the analysis directory | the analysis directory | `scan --out <dir>` |
| `query` | `policy.query.example.json` | the analysis directory | — | `findings`, `inspect`, `validate`, `obligations`, `coverage` |
| `ledger` | `policy.ledger.example.json` | the analysis directory, the ledger and named inputs | the ledger | every `ledger` command except `ledger validate --module` |
| `ledger-module` | `policy.ledger-module.example.json` | the module, the analysis directory and the ledger | the ledger | `ledger validate --module` |

The `query` policy deliberately does **not** grant write access: querying a
dataset is read-only. The `artifact` policy grants write access only to the
analysis directory, never to the module.

## Invocation

The skill operates `rille` 0.0.5. The published package runs through
`moonx`:

```bash
moonx Luna-Flow/rille/cmd/rille@0.0.5 help
moonx --experimental-policy "$POLICY" \
  Luna-Flow/rille/cmd/rille@0.0.5 <command> [args...]
```

The procedures run every command through `rille_run`
([`scripts/rille-run.sh`](scripts/rille-run.sh)) with an executable built
from the release tag `v0.0.5`, as `references/commands.md` ("Running the
pinned build") describes: the wasm build under one policy per class, or the
native build, which enforces no policy and runs with the invoking user's
permissions. `rille version` prints `rille 0.0.5 (commit <hash>)`; P00
records it. Do not fall back to `@0.0.4`: it lacks `coverage`,
`obligations`, `ledger` and compact findings.

## Layout

- `SKILL.md` — the operating handbook: pre-flight, routing by symptom, gates
  G0–G6, hard stops and the output contract.
- `references/procedures/` — P01 (scope and recovery), P02 (probes) and
  P10–P70, one per task.
- `references/gates.md` — the gate state machine G0–G6: allowed transitions,
  terminal dispositions and the record each gate writes.
- `references/` — facts and schemas the procedures cite: commands, evidence,
  transformations, claims, coverage, troubleshooting, triage, verification,
  workflow and negative examples.
- `scripts/rille-run.sh` — `rille_run`, the one way the procedures invoke
  rille; `scripts/rille-run.test.sh` tests it.
- `policy.*.example.json` — one example policy per `rille_run` class.
- `examples/procedures/` — runnable probe modules for P10–P70;
  `examples/verification/` — the oracle fixture; `examples/ledger-session.md` —
  a ledger transcript; `examples/traces.md` — a worked gate trace per procedure.
