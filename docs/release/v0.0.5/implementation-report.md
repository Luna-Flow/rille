# Rille v0.0.5 (unreleased) — changes and validation

This branch carries the unreleased v0.0.5 work on top of the published 0.0.4.
`moon.mod` still says `0.0.4`; nothing here is published, tagged or merged.
Every statement below is checked on the checked-in fixtures; the raw logs of
the final run are in
[`evaluation/release-0.0.5/v0.0.5/logs/gate/`](../../../evaluation/release-0.0.5/v0.0.5/logs/gate/SUMMARY)
and the measurements in
[`evaluation/release-0.0.5/v0.0.5/`](../../../evaluation/release-0.0.5/v0.0.5/README.md).

## Final checks

| Check | Result |
| --- | --- |
| `moon fmt` | no source file changed |
| `moon check --target all` | exit 0 |
| `moon test --target native`, `wasm-gc`, `js`, `wasm` | 417/417 on each, no target substituted |
| `moon info` | exit 0, no `.mbti` change |
| release build (`native`) | exit 0 |
| `transformation_correctness` over every plan of three fixtures (all seven kinds) | `unknown` in all 38 plans; none reaches `obligations_met` |
| a dataset written by the released 0.0.4 binary | validates (`ok: true`) and pages |
| legacy `graph` (json, text) and `audit` | byte-identical to 0.0.4 on the compared entries |

Not run: the pinned `moonbitlang/core@889712cf` workload and the external
agent benchmark (neither is available offline), `moonx --experimental-policy`
enforcement and symlink isolation (not available in this environment), and the
manual site build (an external tool).

## What changed since 0.0.4

### Bounded queries

| Surface | v0.0.4 | v0.0.5 | What replaced what |
| --- | --- | --- | --- |
| scan of a written dataset | 15,908 | 2,068 (`--format summary`, with coverage accounting) | the manifest is named, not printed |
| inventory | 16,962 | 622 (`--format summary --package semantics`) | counts instead of every declaration |
| listing candidates | 2,024, no source location | 2,951 with 3 exact first sites | three 3,391-byte inspects become unnecessary |
| rule overview | none | 415 (`--group-by rule`) | one aggregation pass |
| shortlist evidence | 46,959 (3 x `inspect --view evidence`) | 10,066 (`--with-evidence`, 3 candidates) | bounded summaries with at most three exact propositions |
| several candidates | one request per id | one `rille.inspect-batch/1` envelope | planned artifacts read once each |
| investigation state | none | ledger events, replayed | restart without re-reading |

Stdout bytes on the acceptance fixture, package `semantics`, native target,
same selection. The analysis itself differs (v0.0.5 records typed subjects and
separate path facts), so one full evidence inspect is larger in v0.0.5 (30,521
bytes) and the bounded surfaces are what shrink the output. A compact page is
built from its window only: each record is projected and serialized once, at
most one record past the page is read while records remain, and the result
equals the previous exhaustive algorithm for every byte budget.

### Boolean evidence

- `predicate_equivalence` is a universal statement over the exact finite model
  and exactly the candidate's sites (semantic model `semantic-local/4`). It is
  never qualified by a path: two sites' paths can be jointly unsatisfiable,
  which would make any pair vacuously equal. An immutable local Bool alias is
  substituted per scope, so the same alias text bound to different parameters
  is refuted with a counterexample.
- The path facts are separate, local records per exact site:
  `path_unsatisfiable`, `path_implies_condition` and `path_implies_negation`.
  An unreachable path makes the implications `unknown`, never vacuously
  `proven`.

### Rewrite obligation plans

`rille obligations --kind <kind> [--site <site>]` lists the fixed table of
every obligation the rewrite needs (seven kinds), independent of what the
dataset holds. A row is `proven`, `refuted`, `unknown` or `missing`; a refuted
row makes the plan `blocked`. Records are admitted only from the dataset's own
validated evidence set, with the same snapshot, target, model kind and
assumptions and a typed subject; a site-scoped row is answered only for the
site named with `--site`. Only two rows can be discharged by the analyzer
today, so no plan on the fixtures reaches `obligations_met`, and that status
would not certify a transformation either. The response has an exact,
all-or-nothing byte budget.

### Coverage and exact selection

- A directory that cannot be listed or an entry that cannot be classified is
  recorded as a discovery failure and bound into the snapshot identity, never
  treated as empty.
- Every entry record stores its stage statuses; `validate` checks the recorded
  selection against the entry records one to one.
- The coverage summary states a `complete_claim` (`complete_known_scope`,
  `discovery_incomplete`, `partial`, `unknown`); `rille coverage` pages the
  full entry traces with a bounded cursor.
- `inventory` and `coverage` print a framed `rille.declaration/1:` selector,
  bound to its snapshot and target, that `scan --declaration-id` accepts
  exactly; ambiguous display text is refused.

### Ledger

- Every source location needs lines and columns of at least 1 and a
  non-reversed range. `ledger validate --module ROOT` reads `moon.mod` and the
  cited sources read-only, refuses bytes that are not UTF-8 or differ from the
  stored digest, and checks line and column bounds; without it the report says
  `source_bounds_verified: false`.
- Cited analyzer records are read through the same validated reader as the
  plans, which `validate` now also runs on every evidence artifact. An
  `analyzer_fact` relation must agree with the machine judgment: `supports`
  needs `proven`, `contradicts` needs `refuted`, `unknown` is only
  `inconclusive`.
- Every historical annotation is validated; required arrays are strict;
  set-valued ids are unique; `root_cause_key` is non-blank; a `proven`
  decision citing contradicting evidence is refused.

### Internal cleanup

Shared identity framing, JSON field readers and an overflow-checked cursor
offset live in `src/internal/frame`; the findings cursor no longer wraps an
oversized offset to a valid position.

## Compatibility

- `rille.analysis/2` stays readable: a dataset written by the 0.0.4 binary
  validates and queries with this tree.
- `rille.findings/1`, the graph and audit documents and the legacy
  `rille.scan/1` reply are unchanged. New surfaces are additive:
  `rille.findings/2`, `rille.finding-groups/1`, `rille.inspect-batch/1`,
  `rille.scan-summary/1`, `rille.inventory-summary/1`, `rille.obligations/1`,
  `rille.coverage/1`, `rille.ledger-*`.
- Unreleased schema additions: `source_inputs.discovery_failures` (present only
  when discovery failed, so complete snapshots keep their ids), per-entry
  `stages`, typed evidence `subject` records, the `selector` and
  `source_snapshot` fields of `rille.inventory/1`, the coverage fields of
  `rille.scan-summary/1`, the plan rows, `semantic_model_version`,
  `observations` and `necessary_not_planned` of `rille.obligations/1`,
  `source_bounds_verified` and `source_reference_validation` of
  `rille.ledger-validate/1`, and `reviewed_claim_judgment.cited_evidence_conflict`
  in ledger decisions.
- A legacy `v1` findings cursor keeps working; a compact `v2` cursor is never
  interpreted as `v1` and vice versa.
- `skill/SKILL.md` separates the published `@0.0.4` commands from the
  working-tree ones.

## Limitations

- **No atomic rename** in the file API used here: a ledger write is an
  existence check followed by a write, under a single-writer assumption; a
  partial write is detected on replay and never repaired. The hash chain gives
  internal consistency, not authenticity or rollback detection.
- **No source text in the dataset**: source bounds are checked only by
  `ledger validate --module`. A CRLF source counts `\r` as a column.
- **The Boolean model is local and finite**: `value_stability` and
  `same_runtime_value` stay `unknown` where a value is assigned, loop-joined
  or invalidated by an unknown call; the domain is capped at 12 parameters and
  an alias chain longer than four is refused.
- **Discovery completeness is about the module, not the selection**: a
  declaration gap anywhere in the module (such as the acceptance fixture's
  deliberate parse error) makes `complete_claim` `discovery_incomplete` even
  when every selected entry completed.
- **Path containment** is component normalization plus host policy; there is
  no canonicalize call, so symlinks are not policy-checked here.
- A structural dataset holds no evidence, so `rille obligations` refuses it.

## Open before a release

- Run the pinned `moonbitlang/core@889712cf` workload and the external agent
  benchmark.
- Exercise `moonx --experimental-policy` with a read-only dataset and a
  writable ledger, and symlink isolation.
- Bump the version, which is the owner's decision.

## Reproducing

```bash
moon fmt
moon check --target all
moon test --target wasm-gc   # and native, js, wasm: 417/417 each
moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx   # measurements.json
moon run evaluation/release-0.0.5/baseline/run_baseline.mbtx   # 0.0.4 baseline
```
