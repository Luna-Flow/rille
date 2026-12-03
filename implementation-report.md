# Implementation report

Status of the Rille milestone handoff (S01–S14) against the reference
baselines. The checkout is exactly the pinned rille baseline; nothing has
been pushed, and no Floating/Core change was made.

- Rille checkout: `39d7c475f36fe872d44ba4a09f654fa45f1686f0` (matches the
  handoff baseline).
- Floating / historical Core checkouts: not present in this environment —
  **NOT_RUN** for every real-consumer measurement below.

## Baseline validation

- `moon check --target all` — exit 0 (124 tasks, clean).
- `moon test` — 59 passed before changes; 88 passed after this milestone.

## Status per task

| Task | Status | Where |
| --- | --- | --- |
| S01 Resolver reuse | **COMPLETE** | `src/resolve`, `src/walk` |
| S02 GraphIndex | **COMPLETE** | `src/query` |
| S03 same expansions | **COMPLETE** | `src/query`, `src/render`, `src/cmd/rille` |
| S04 rule algebra | **COMPLETE** | `src/audit` |
| S05 structural rules | **COMPLETE** | `src/audit/structural` |
| S06 batch consumer | **COMPLETE** | `src/audit` (document), `src/cmd/rille` (driver) |
| S07 semantic projection | **DEFERRED** | — |
| S08 regions | **DEFERRED** | — |
| S09 binding / dataflow | **DEFERRED** | — |
| S10 effect algebra | **COMPLETE** | `src/flow` |
| S11 semantic rules | **DEFERRED** | — |
| S12 finite Bool domain | **DEFERRED** | — |
| S13 partition | **DEFERRED** | — |
| S14 Floating consumer | **DEFERRED** | — |

P0 (S01–S06) is complete and tested. P1 is partially complete: the effect
algebra (S10) is delivered as a self-contained, fully-tested unit; S07–S09
and S11 need the parser-free semantic projection, which is a larger effort
and is left deferred rather than half-built. P2 (S12–S14) is deferred until
the P1 gates pass.

## S01 Resolver reuse

- Added `Resolver::target(Self) -> String` and
  `walk::draw_with(@resolve.Resolver, package_path~, entry~, depth~)`.
- `draw` now delegates to `draw_with` with a fresh resolver; the two produce
  byte-identical graphs.
- Tests: a counting loader proves each package loads once per resolver;
  `draw` vs `draw_with` byte equality; negative cache is documented in the
  `draw_with` contract.

## S02 GraphIndex

- New package `src/query`: `GraphIndex::new/graph/occurrences/parent/subtree/
  same_expansions` and `ExpansionGroup::representative/members`.
- Indices built once in `O(N)`; queries `O(1)+output`; all iteration in
  pre-order; `same_expansions` groups by exact bottom-up structural interning
  (no hash collision can join two different subtrees).
- Tests cover occurrences (partition, pre-order), parent/subtree (root,
  absent id), and same-expansion grouping (identical vs differing resolution,
  no group of one).

## S03 same expansions

- `render::test_list_view` adds `fold~` and `hide~`; `test_list` delegates.
  Fold collapses a repeated expansion to a `T8-T9  same as T2-T3  …  call at
  file:line` reference line; hide takes an explicit function-name list and
  ends with `hidden: N tests in … (--hide)`. Numbering stays the full
  graph's. `rille.graph/1` is unchanged.
- CLI: `--fold` and `--hide NAMES` on `rille graph`.

## S04 rule algebra

- New package `src/audit`: `Subject`, `Rule`, `RuleSet`, `Finding`,
  `RuleReport`, `RunReport`, `RuleExecution`, `RuleStatus`, `FindingError`.
- Tests: monoid laws (associativity, `empty` unit), duplicate rules run
  twice, the three report constructors, `Finding::new` rejects empty/foreign
  anchors, and two custom-rule examples through the checked factory.

## S05 structural rules

- New package `src/audit/structural`: `repeated_condition_text`,
  `deep_nesting`, `decision_density`, `similar_branch_shape`,
  `similar_loop_shape`, with `RuleArgError` for non-positive thresholds.
  Rules scope to each function's own sites; versions record normalization
  (white-space collapse) and threshold. Findings are hypotheses, never
  proofs.

## S06 batch consumer

- `src/audit/batch.mbt`: `BatchEntry`, `EntryAudit`, `EntryOutcome`,
  `AuditBatch::to_json` — the deterministic `rille.audit/1` document,
  separate from `rille.graph/1`, with producer, module, target, and one entry
  per batch entry (entry → rule → finding order).
- `src/cmd/rille/audit.mbt`: `rille audit` reuses one resolver, records each
  entry's `Result` (a failed entry never aborts the batch), and prints the
  document. Tests: resolver reuse (counting loader), per-entry failure, and
  byte determinism.

## S10 effect algebra

- New package `src/flow`: `EffectKind` (8 kinds), `Effect::empty/unknown/
  singleton/join/may_have/subset_of/kinds` over a private bitset.
- Tests: membership of empty/unknown/singletons; join commutative,
  idempotent, with `empty` unit and `unknown` absorbing — checked over all
  256 summaries; associativity bit-by-bit; `subset_of` antisymmetry over all
  pairs.

## API deviations from the proposal

- `Subject::graph(Self) -> @graph.Graph` added: rules and `Finding::new`
  need the owning graph to derive sites/spans; the proposal's `Subject`
  listed only `index` and `producer`.
- `Finding::evidence(Self) -> String` added: a finding carries evidence, and
  the serializer needs it; the proposal listed only `summary`.
- `Effect::kinds(Self) -> Array[EffectKind]` and
  `EffectKind::name(Self) -> String` added: needed for diagnostics and for
  the exhaustive tests.
- `walk::draw_with` and `Resolver::target` are exactly as proposed.
- The `audit` and `flow` `.mbti` files are generated by `moon check`; the
  proposal's RFC signatures were checked against actual MoonBit syntax and
  adapted where the sketch was not compiling code.

## Validation

- `moon check --target all` — exit 0 after all changes.
- `moon test` — 88 passed, 0 failed.
- `moon fmt` — clean.
- Real consumers (Core whole-repo audit, Floating route review): **NOT_RUN** —
  the pinned Core and Floating worktrees are not available in this
  environment.

## Remaining blockers / deferred work

- S07–S09, S11 (semantic projection, regions, binding/dataflow, semantic
  rules): deferred. These need a parser-free semantic view over
  `moonbitlang/parser`'s AST; no such projection is implemented yet, and the
  existing `syntax.Expr` is lossy (it already drops assignment lvalues and
  partial references), so a faithful first-class semantic projection is a
  separate, larger effort. Deliberately not half-built.
- S12–S14 (finite Bool domain, partition, Floating consumer): deferred until
  the P1 gates pass; the pinned Floating checkout is not available to drive
  S14.
- No push, no Floating/Core modification, no release; versioning is the
  maintainer's decision.

## v0.0.4 addendum

v0.0.4 builds on the v0.0.3 layers without replacing them:

- `inventory`, `scan`, `dataset`, `semantic`, `reason` and `evidence` are new
  packages; `graph`, `query`, `resolve`, `walk`, `flow`, the five structural
  rules and `audit` keep their behavior and JSON compatibility.
- The release gates were run in this checkout: `moon fmt`, `moon check
  --target all --deny-warn`, `moon test --deny-warn` (147 tests) and the
  evaluation validator (5 artifacts, 0 errors).
- `moon info` could not be run because the sandbox refused the process; the
  interfaces were regenerated by `moon check`, and the generated `mbti`
  files are present for every new package.
- MoonBit Core and Floating are `NOT_RUN`: no pinned checkout is available.
  Their absence is recorded in `evaluation/manifest.json`, not hidden.
- No commit was pushed and no PR was opened: maintainer authorization is
  required.