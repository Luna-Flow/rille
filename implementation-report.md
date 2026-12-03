# Implementation report — Rille v0.0.4 and Review Round 1

State of the v0.0.4 release candidate after Review Round 1.

- Repository: `Luna-Flow/rille`, branch `release/v0.0.4`
- Baseline: `a8d0b0f71c9e38b2ab4b1f99cfdf0540d1f8c6f8` (v0.0.3)
- Review base commit: `46dd634` (`feat` + two `docs` commits for v0.0.4)
- Nothing was pushed, merged, published or released. The version bump and the
  release decision remain the maintainer's.

## 1. What v0.0.4 adds

The structural rules, the decision graph, the resolver and `rille.graph/1`,
`rille.audit/1` are unchanged: the v0.0.3 binary and this tree produce the same
audit documents on the same inputs (§5). v0.0.4 adds a scoped analysis pipeline
above them.

| Package | Role | Documents |
| --- | --- | --- |
| `src/inventory` | package/file/declaration discovery, target selection, structured `DeclarationId`, accounting | `rille.inventory/1` |
| `src/scan` | one resolver per scan, scoped entries, per-entry coverage, cross-entry deduplication, finding keys | `rille.scan/1` |
| `src/dataset` | persistent analysis model: candidates, entries, evidence, statistics, bounded queries | `rille.analysis/1` |
| `src/semantic` | parser-free local semantic model: bindings, definitions, conditions, regions, effects, finite Bool domain | — |
| `src/reason` | finite Boolean reasoning with an explicit budget and an independent reference evaluator | — |
| `src/evidence` | evidence records and obligation aggregation for repeated conditions and similar shapes | — |
| `src/cmd/rille` | `inventory`, `scan`, `findings`, `inspect` commands (plus the v0.0.3 commands) | all of the above |

Design documents: `doc/manual/design/{inventory,dataset,semantic,reason,evidence}.md`
and `doc/manual/api/*`. The workflow tutorial is
`doc/manual/tutorial/workflow.md`.

Explicit non-goals kept out of this release: no SSA construction, no SMT
solver, no automatic rewriting, and no confidence scores. Every judgment is
`proven`, `refuted` or `unknown` with a stated reason.

## 2. Review Round 1 dispositions

| Item | Change | Where | Regression |
| --- | --- | --- | --- |
| P0-01 candidate identity | `ScanFinding::key()` is public; the dataset stores the finding key per candidate (`Dataset::finding_key`) and evidence lookups go through a `Map[FindingKey, ScanFinding]`. The "find the finding that looks most like this candidate" heuristic is gone. | `src/scan/scan.mbt`, `src/dataset/{model,build}.mbt`, `src/evidence/evidence.mbt` | `evidence_wbtest.mbt`: "two findings with equal rule, summary and count keep their own evidence" |
| P0-02 occurrence identity | `ScanOccurrence` carries the exact `DeclarationId`; `evidence::context_of` requires the same declaration, an exactly equal span and equal normalized text, and returns an explicit `Unknown` reason on ambiguity or absence instead of guessing. | `src/scan/scan.mbt`, `src/evidence/evidence.mbt` | `evidence_wbtest.mbt`: "exact spans distinguish identical conditions on one line", "shadowing is not treated as the same binding" |
| P0-03 model identity | `VarId` carries the full model identity (`id`, `origin`, `configuration`) plus its binding function and ordinal; `Model::identity()` is one string; `Model::compatible` rejects a different origin, configuration, domain or assumption set. A formula from one model can never be compared with another. | `src/reason/reason.mbt`, `src/semantic/semantic.mbt` | `reason_wbtest.mbt`: "independently created program models are incompatible" |
| P0-04 declaration identity | `semantic::FunctionKey` is a `DeclarationId`, not a package/name pair; `SemanticIndex::build` matches the exact declaration and its file; `SiteRef` carries the declaration; the scan verifies that a drawn graph belongs to the requested declaration and records a mismatched graph as failed coverage. | `src/semantic/semantic.mbt`, `src/dataset/{model,json}.mbt`, `src/scan/scan.mbt` | `scan_wbtest.mbt`: "a drawn graph is checked against the requested declaration" |
| P0-05 no unsupported claim | `value_stability` and `same_runtime_value` return `Unknown`, never `Refuted`, for an unstable value: a different reaching definition is not a concrete runtime value difference. Predicate equivalence compares every site. Shape evidence compares the actual `if_then`/`if_else` (or loop-body) effects. `behavior_equivalence` is always `unknown`. Candidate gained `transformation` and `transformation_correctness`, which stays `unknown` until a transformation exists. | `src/evidence/evidence.mbt`, `src/dataset/{model,json}.mbt` | `evidence_wbtest.mbt`: "a complete obligation set is not transformation correctness"; acceptance: "evidence separates a proven, a blocking and an unknown candidate" |
| P0-06 bounded output | `findings` paginates one candidate at a time against the serialized UTF-8 length and recomputes `returned`/`next_cursor`; `inspect` applies a global node budget. Both report explicit block reasons and a recovery hint; a too-small budget is an error, never a silent empty page. | `src/dataset/query.mbt` | `dataset_wbtest.mbt`: "byte-limited cursors reconstruct the ordered candidate set", "a tiny byte budget is explicit, never a silent omission", "serialized length counts UTF-8 bytes and the newline", "inspect applies a global node budget" |
| P0-07 identity and integrity | `digest_text` is SHA-256 (was FNV). `AnalysisConfiguration` is part of the dataset identity (`dataset_id = dataset-<sha256(snapshot|config)>`), evidence records carry their dataset, cursors are bound to the dataset id, and `DatasetView::validate` checks schema, identity, ownership, duplicates, counts and references. The CLI validates on read and fails with exit 4. | `src/inventory/inventory.mbt`, `src/dataset/{model,build,query}.mbt`, `src/cmd/rille/dataset.mbt` | `inventory_wbtest.mbt`: "identity digests are SHA-256"; `dataset_wbtest.mbt`: "dataset, source and configuration identities are distinct" |
| P1-01 scope semantics | `SelectedScope::contains_declaration`; a finding is in scope only when every occurrence's declaration is a selected entry. The dead entry-level path was removed. | `src/inventory/selection.mbt`, `src/scan/scan.mbt` | `scan_wbtest.mbt`: "selected reporting respects function-level scope" |
| P1-02 duplicate detection | Declaration duplicate detection uses `Map[DeclarationId, Unit]`; identity is the structured id, not a display string. | `src/inventory/build.mbt` | `inventory_wbtest.mbt`: "declaration identity is independent of display names" |
| P1-03 evidence and evaluation | Regression corpus for the review's counterexamples; a new independent negative fixture; the evaluation re-measured against the published v0.0.3 binary; the validator now fails the build on any inconsistency and records SHA-256 for every artifact and tool source. | `src/*/*_wbtest.mbt`, `testdata/acceptance/negative`, `evaluation/` | the tests above, plus acceptance: "the negative corpus proves no rewrite" |

## 3. Evidence semantics after the review

The evidence profile now distinguishes three things that used to be conflated:

1. **A different reaching definition** — `refuted` for
   `same_reaching_definition`, an explicitly non-necessary observation.
2. **An unstable value** — `unknown` for `value_stability` and
   `same_runtime_value`, with the reason "no concrete runtime value difference
   was established".
3. **A supported proof** — `proven` only for the finite Boolean model
   (`predicate_equivalence`) and the binding/definition/stability conjunction,
   under the recorded assumptions.

A rewrite is admitted only when every necessary obligation is `proven`, and it
still has no `transformation_correctness` until a transformation is attached.
`testdata/acceptance/negative` contains six functions that a text-only rewrite
would collapse — assigned value, shadowed binding, loop join, intervening call,
opaque predicate, divergent regions — and the acceptance test asserts that none
of them is proven (`candidates_proven: 0`, `candidates_unknown: 7`).

## 4. Validation

Run in this checkout on the review branch:

| Command | Result |
| --- | --- |
| `moon fmt` | clean |
| `moon check --target all --deny-warn` | exit 0, no warnings |
| `moon check --target js`, `--target wasm`, `--target wasm-gc`, `--target native` | exit 0 each |
| `moon test --deny-warn` | **161 passed, 0 failed** |
| `moonx run evaluation/validate.mbtx` | `checked=12 errors=0` |
| `moon info` | **NOT_RUN** — the sandbox refuses the process spawn. Interfaces are regenerated by `moon check`; every new package has its generated `.mbti`. |

`evaluation/validate.mbtx` asserts, among other things: the accounting sums in
every document; the `dataset-`/`snapshot-`/`config-` identity formats and the
analyzer version agreement; evidence ownership and uniqueness; the
`record_counts` and `statistics` agreement; that a candidate claiming
transformation correctness names a transformation; and that the v0.0.3 and
v0.0.4 audit documents for the same workload are line-for-line equal apart from
the producer. It exits 1 on any failure.

## 5. Evaluation results

`evaluation/raw/` holds 11 artifacts, `evaluation/hashes.json` records the
SHA-256 of each and of the 78 tool and fixture sources that produced them, and
`evaluation/README.md` documents the workloads, the adjudication rules and the
exact reproduction commands.

Matched baseline (same input, same flags, only the tool version differs):

| Workload | v0.0.3 bytes | v0.0.4 bytes | Difference |
| --- | --- | --- | --- |
| acceptance fixture, `--package semantics`, 8 entries | 13,594 | 13,594 | producer fields only |
| rille self, `--package walk`, 15 entries | 60,983 | 60,983 | producer fields only |

This is the only matched baseline the environment supports: v0.0.3 had no
`inventory`/`scan`/`findings`/`inspect`, so the new workflows have no baseline
row, and MoonBit Core and Floating remain `NOT_RUN` for lack of a pinned
checkout (recorded in `evaluation/manifest.json`, not hidden).

## 6. Known limitations

- The semantic model is local to a function and conservative: a branch join
  unions reaching definitions, a loop is conservative, and an unknown call
  invalidates. Unsupported syntax is recorded, never approximated.
- Only immutable `Bool` parameters form a finite domain (maximum 12 variables,
  budget 1,000,000 assignments). A predicate outside that subset is `unknown`.
- Shape findings remain metrics: `behavior_equivalence` is never proven.
- No candidate in this release carries a transformation, so no rewrite is
  recommended automatically.
- `moon info` and the Core/Floating workloads could not be run here (§4, §5).

## 7. Prior work

The v0.0.3 foundations this release builds on — resolver reuse, the graph
index, fold/hide expansion rendering, the rule algebra, the five structural
rules, the batch `rille.audit/1` consumer and the effect algebra — are
unchanged and still covered by their original tests.
