# Rille v0.0.5 (unreleased) — changes and validation

> Historical record, written before the release of 0.0.5 on 2026-12-04;
> its "unreleased" wording describes the tree at that time. What was released
> is in the [changelog](../../../CHANGELOG.md).

This branch carries the unreleased v0.0.5 work on top of the published 0.0.4.
`moon.mod` still says `0.0.4`; nothing here is published, tagged or merged.
Every statement below is checked on the checked-in fixtures; the raw logs of
the last run are in
[`evaluation/release-0.0.5/v0.0.5/logs/closure/`](../../../evaluation/release-0.0.5/v0.0.5/logs/closure/README.md)
(the closure of the last review findings is in
[`correctness-closure-report.md`](correctness-closure-report.md), the one
before it in [`final-closure-report.md`](final-closure-report.md))
and the measurements in
[`evaluation/release-0.0.5/v0.0.5/`](../../../evaluation/release-0.0.5/v0.0.5/README.md).

## Final checks

| Check | Result |
| --- | --- |
| `moon fmt` | no source file changed |
| `moon check --target all` | exit 0 |
| `moon test --target native`, `wasm-gc`, `js`, `wasm` | 510/510 on each, no target substituted |
| `moon info` | exit 0, no `.mbti` change |
| release builds (`native`, `wasm`) | exit 0 |
| `transformation_correctness` over every plan of four fixtures (all seven kinds) | `unknown` in all 50 plans, none certifies a transformation, none reaches `obligations_met`; 48 kind/rule pairs refused |
| a dataset written by the released 0.0.4 binary | validates (`ok: true`); `findings`, `coverage` and the compact shortlist with evidence read it |
| legacy `graph` (json, text) and `audit` | byte-identical to 0.0.4 on the compared entries |
| read-only sandbox policy (`moonrun --policy`, wasm) | module readable: exit 0; module not readable: exit 3; `scan --out`: exit 3, nothing written |
| symlink leaving the module | under the policy: not followed, `discovery_incomplete`; native without a policy: followed |

The pinned `moonbitlang/core@889712cf` workload (tree `7ac46564…`, package
`builtin`, target `native`) was run later, from a local checkout of that
commit exported with `git archive`. Before exact declaration identity: 1,320
selected entries, 1,234 complete, 86 failed, `complete_claim: partial`
(`evaluation/release-0.0.5/v0.0.5/logs/skill/`, steps 110–114). Now: 1,274
selected, all complete, `complete_claim: complete_known_scope`, `validate`
ok; the 46 entries fewer are declarations whose `#cfg` excludes `native`,
each recorded as a `target_excluded_declaration` diagnostic
(`evaluation/release-0.0.5/v0.0.5/logs/core-recovery/`, and `logs/final/`
steps 110–114). With target gates applied to call resolution and exact
recursion identity (`logs/closure/core/`), the same 1,274 declarations
complete with the same 147 candidate ids; 50 formerly ambiguous calls and 4
false back edges now resolve.

Not run: the external agent benchmark, `moonx` on the registry package
(v0.0.5 is not published; the same policy files were exercised through
`moonrun --policy` on the local build, and the smoke test for the published
package is prepared), and the full manual site build (it fails on this
workspace for a reason recorded in the closure report; the manual's catalog
check passes).

## What changed since 0.0.4

### Bounded queries

| Surface | v0.0.4 | v0.0.5 | What replaced what |
| --- | --- | --- | --- |
| scan of a written dataset | 15,908 | 2,068 (`--format summary`, with coverage accounting) | the manifest is named, not printed |
| inventory | 16,962 | 622 (`--format summary --package semantics`) | counts instead of every declaration |
| listing candidates | 2,024, no source location | 2,951 with 3 exact first sites | three 3,391-byte inspects become unnecessary |
| rule overview | none | 415 (`--group-by rule`) | one aggregation pass |
| shortlist evidence | 46,959 (3 x `inspect --view evidence`) | 11,752 (`--with-evidence`, 3 candidates) | bounded summaries with at most three exact propositions, each with its admission |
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

### Model identities and semantic admission

- A model identity (`model-identity/v1`) is decoded completely: every
  length-prefixed atom and list, canonical lengths and integers, strict UTF-8,
  no trailing bytes, and the decoded identity must re-encode to exactly the
  stored text. A program model must name the dataset's snapshot, target and
  semantic version, agree with its record's kind, assumptions and domain, and
  belong to the declaration of a site of its subject.
- One function, `interpret_evidence`, decides what a validated record may be
  taken to say, and the obligation planner, ledger analyzer facts and the
  compact summary all ask it. A Boolean semantic record (`predicate_equivalence`
  and the three path facts) is current only in a `semantic-local/4` dataset, in
  a finite Boolean program model owned by every site of its subject, with the
  model's exact assumptions, and over the subject its judgment takes: a proof
  of `predicate_equivalence` over all sites (at least two), its refutation over
  a site pair, a path fact over one exact site whose premise is available;
  anything else keeps its raw judgment but has the
  effective judgment `unknown`, with a stable reason
  (`withdrawn_semantic_model`, `incompatible_proposition_subject`,
  `foreign_declaration`, `invalid_witness`, …).
  Structural observations keep their own judgment and are never a semantic
  proof. Records of `semantic-local/2` and `semantic-local/3` datasets stay
  readable as historical observations.
- A refutation needs a witness that is a complete valuation of the model's
  domain: every variable exactly once and nothing else. A model with no
  variables has exactly one valuation, the empty one, so an empty witness is
  valid there and a missing one is not.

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
- A coverage entry page carries a bounded summary whose size does not grow
  with the number of packages; the per-package, per-reason, per-declaration-kind
  and per-status counts are paged separately with `rille coverage --group-by`
  (`rille.coverage-groups/1`). Both page kinds fit `--max-output-bytes`
  exactly, and their cursors are bound to mode, dimension, status filter and
  dataset.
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
  `analyzer_fact` relation must agree with the record's effective judgment, and
  `supports` and `contradicts` need an admissible record: `supports` needs
  `proven`, `contradicts` needs `refuted`, and a historical, undecided or
  rejected record is only `inconclusive`. A refused fact changes nothing in the
  ledger, and a history that already cites one is reported, not rewritten.

### Compact shortlist with evidence

`findings --format compact --with-evidence` reads each candidate's records
through the validated evidence reader, so it refuses exactly what `validate`,
`obligations` and the ledger refuse. Its summary separates
`raw_judgment_counts` from `effective_judgment_counts`, counts current
semantic, historical, structural, undecided and rejected records, and states
each excerpt's admission and reason.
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
  `rille.coverage/1`, `rille.coverage-groups/1`, `rille.ledger-*`.
- Unreleased schema additions: `source_inputs.discovery_failures` (present only
  when discovery failed, so complete snapshots keep their ids), per-entry
  `stages`, typed evidence `subject` records, the `selector` and
  `source_snapshot` fields of `rille.inventory/1`, the coverage fields of
  `rille.scan-summary/1`, the plan rows, `semantic_model_version`,
  `observations` and `necessary_not_planned` of `rille.obligations/1`,
  `source_bounds_verified` and `source_reference_validation` of
  `rille.ledger-validate/1`, and `reviewed_claim_judgment.cited_evidence_conflict`
  in ledger decisions, and `unresolved_occurrence` on a candidate site whose
  owner is not known (absent on every owned site, so owned candidate ids are
  unchanged).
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
  no canonicalize call. Under a read-only `moonrun` policy a symlink leaving
  the module is not followed and discovery reports it; natively, without a
  policy, it is followed.
- **Opening a dataset on wasm-gc** costs time linear in the bytes read
  (0.55 s for a 1,030-package dataset against 0.019 s natively), because
  `moonbitlang/x/fs` copies a file one byte per host call on that target.
- Under a read-only policy, `scan --out` is refused before anything is
  written, but its message names the first ancestor directory it could not
  create rather than the requested `--out`.
- A structural dataset holds no evidence, so `rille obligations` refuses it.

## Open before a release

- Run the external agent benchmark.
- Exercise `moonx --experimental-policy` on the published package with a
  read-only dataset and a writable ledger.
- Bump the version, which is the owner's decision.

## Reproducing

```bash
moon fmt
moon check --target all
moon test --target wasm-gc   # and native, js, wasm: 510/510 each
moon run scripts/doccheck/check.mbtx                            # documentation facts
moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx   # measurements.json
moon run evaluation/release-0.0.5/baseline/run_baseline.mbtx   # 0.0.4 baseline
```
