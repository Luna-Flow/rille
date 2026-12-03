# Review Round 2 — status and evidence

Base: `25942d37bb1c08bf70abedeec1c9e6e789eebd35`. Branch `release/v0.0.4`.
Nothing was pushed, merged or released.

This report records what was implemented, the command that observed it and what
remains. A stage is called complete only where its tests and checks actually
ran; everything else is marked **NOT DONE** or **NOT_RUN** and listed in §4.

## 1. Commits

| Stage | Commit | Contents |
| --- | --- | --- |
| 0 | `d8a4bd5` | frozen baseline, environment, command logs, failure reproduction rules |
| 1 | `5850ad8` | canonical source/configuration identity, input manifest, SHA-256 framing |
| 2 | `c441a71` | one declaration/entry identity from scan to graph, graph artifacts |
| 3 | `252b313` | structured model identity, honest atomic evidence, no fake contracts |
| 4 | `a1a3d34` | `rille.analysis/2` persistence, artifact refs, strict validator, `rille validate` |
| 5 | `c59a063` | byte-bounded pages, cursor exhaustiveness, lazy inspection |
| A | `d62d60e` | inspect graph lookup by exact entry identity |
| B | `6f83138` | inspect byte budgets enforced; truncation removed |
| C | `d8753ec` | full reference validation: entries, graphs, occurrence nodes/spans/sites |
| D | `4a46735` | manifest identity/configuration consistency against decoded authority |
| E | `f02aa60` | candidate identity structurally encoded and snapshot-bound |
| 6 | `308946f` | resolution-name grouping, linear accumulation, split coverage |
| 7 | — | this file (§3) |

## 2. Stage 1–5 results

| Stage | Change | Regression tests | Observed |
| --- | --- | --- | --- |
| 1 | `Repository` carries an immutable `SourceInputManifest` captured at read time (module config, every `moon.pkg` including missing/unreadable/invalid, every source file, target condition). Canonical length-framed encoding; duplicate conflicting inputs raise. `AnalysisConfiguration::id` covers schema, analyzer build commit, target, profile, finding scope, depth, ordered rules, semantic model version/limits and the exact selected declarations. | `src/inventory/identity_wbtest.mbt` (16), `src/dataset/identity_wbtest.mbt` (12), `src/cmd/rille/identity_wbtest.mbt` (2) | `moon test` green; each sensitivity case asserts the exact id inequality, and the disk path asserts `origin="disk"`, per-file digests and a `Missing` package config |
| 2 | `EntryId = {DeclarationId, depth}`; structured `OccurrenceId`; `SiteAnchor` carries exact declaration ownership and is part of `FindingKey`; dataset wraps the scan entry, serializes `entry-<sha256>`, derives graph ids from source, config and entry; `context_of` resolves entry → graph → node with site/span/owner verification; `graph_excerpt` copies instead of mutating. | `src/scan/entry_wbtest.mbt` (4), `src/dataset/graph_wbtest.mbt` (4) | same-name declarations stay two entries; an ambiguous draw is a failed entry with its reason; swapping a graph is rejected; `inspect` twice leaves the stored graph byte-identical |
| 3 | `reason` owns `ModelIdentity` (Program/Abstract) with the exact declaration encoding supplied by `semantic`; `VarId` carries it; `compatible` compares structurally; foreign atoms are rejected. Evidence: `same_region_kind` three-state, `region_compatibility` always unknown, `same_runtime_value` never proven, stability needs supported expressions, effect categories prove only `same_effect_kinds`, predicate equivalence checks every site, and a candidate without a transformation has no obligation contract. | `src/reason/reason_wbtest.mbt` (8), `src/evidence/propositions_wbtest.mbt` (8), updated `evidence_wbtest` | 209 → 230 tests; the two round-1 tests that asserted candidate-level proof were rewritten to assert the atomic claim plus an unknown obligation status |
| 4 | Two-stage identity (`analysis-…` from source+config, `dataset-…` from the key plus every artifact digest), manifest with `artifacts[]`, owners, counts and completion, manifest written last. Strict decoders collect errors instead of defaulting required fields; `validate_metadata` / `validate_artifact` / `validate_full`; `rille validate --db`; findings checks metadata only, inspect checks what it reads; `rille.analysis/1` is rejected explicitly. | `src/dataset/validation_wbtest.mbt` (17) | every mutation is rejected, including swaps and edits whose manifest checksums were recomputed first |
| 5 | Findings builds a fresh page per attempt and shrinks it until it fits; `BudgetTooSmall` instead of an empty page; compact summaries; cursor bound to dataset, filter and offset. `inspect_plan` + CLI read exactly the planned artifacts and verify each against its reference. | `src/dataset/paging_wbtest.mbt` (3), two rewritten budget tests | three budgets reconstruct the same ordered candidate set; a too-small budget raises; a plan names only the needed artifacts |

Commands run for every commit: `moon fmt`, `moon check --target all --deny-warn`,
`moon test --deny-warn`. Latest: **247 passed, 0 failed**, check exit 0.

## 3. Stage 7 checklist

| Item | Result |
| --- | --- |
| `moon fmt` | clean |
| `moon check --target all --deny-warn` | exit 0 |
| `moon test --deny-warn` (native) | 247 passed, 0 failed |
| `moon test --target wasm-gc --deny-warn` | 247 passed, 0 failed |
| `moon test --target js --deny-warn` | 247 passed, 0 failed (`node` is now available) |
| `moon test --target wasm --deny-warn` | 247 passed, 0 failed |
| `moon info` | **NOT_RUN**: the sandbox refuses the process spawn; interfaces regenerated by `moon check` only |
| v0.0.3 baseline re-measurement | **NOT_RUN**: the v0.0.3 baseline worktree is not present in this checkout |
| performance benchmark (3 repetitions) | 3 reps of `scan --package walk --profile evidence --out`: manifest 46,931 B, entries 6,316 B each |
| full-repository / package scan + `rille validate` | `scan --package walk --profile evidence --out` exit 0; `validate --db` reports `ok: true` |
| Docs / skill / changelog for `rille.analysis/2`, `rille validate`, the new budget contract | updated |
| `review-round-2.md` | this file |
| Archive with `SHA256SUMS` | produced from the committed tree; hash recorded next to it |

## 4. What is not implemented

Stage 6 is implemented (`308946f`): duplicate detection groups by the
resolution-name key (package, display name, kind), per-entry findings are
accumulated through a `Map[EntryId, Array[ScanFinding]]` built once, and `scan`
reports structural, resolution and semantic coverage separately. The accounting
still counts exactly one structural record per entry.

The only measurements that could not be repeated in this checkout are the
v0.0.3 baseline re-measurement (the baseline worktree is not present) and
`moon info` (the sandbox refuses the process spawn). Both are recorded
`NOT_RUN`, not substituted with earlier numbers.

## 5. Stop-condition audit

| Condition | Status |
| --- | --- |
| Display names identify different entries/models/graphs but query or evidence uses display equality | **Addressed**: entry identity is the exact declaration; graph ownership and evidence lookups are exact; tests cover same-name declarations, depth variants and swapped graphs |
| Configuration-only changes do not affect source identity | **Addressed**: imports, target condition, `moon.mod`, source bytes, target, profile, rules, build stamp and scope each move the id; discovery order does not |
| Foreign atom accepted | **Addressed**: `reason_wbtest` rejects an atom from another program model even at the same index |
| Unknown/opaque expression treated as pure | **Addressed**: empty bindings and unsupported expressions yield `unknown` for stability; `propositions_wbtest` pins it |
| Equal region/effect categories imply semantic equality | **Addressed**: `region_compatibility` and `behavior_equivalence` are always unknown; only `same_region_kind` and `same_effect_kinds` may be proven |
| Unimplemented transformation claimed `Proven` | **Addressed**: obligation status is unknown without a transformation; the validator rejects a `transformation_correctness: proven` without a transformation |
| Full validator accepts malformed, incomplete or cross-linked data, including corruption with recomputed checksums | **Addressed** for the cases in `validation_wbtest`: missing/extra artifacts, swapped graphs, broken edges, duplicate candidates/nodes, corrupt JSONL, edited configuration or source inputs, edited statistics, traversal, old schema |
| Successful query exceeds the byte limit | **Addressed**: every returned page is checked with `serialized_length`; the paging test fails on any overflow |
| Cursor skips records | **Addressed**: three budgets reconstruct the unbounded ordered set exactly |
| `inspect` loads unrelated payloads | **Addressed**: `inspect_plan` and the CLI read only the planned artifacts; summary reads none |
| Scope/coverage counters disagree or silently omit failures | **Addressed**: structural, resolution and semantic coverage are separate records; resolution is partial on unresolved calls/unknown targets; semantic is `NotRequested` under a structural profile |

Every mandatory stop condition is now addressed; see §7 for the decisions
still left to the maintainer.

## 6. New defects found while implementing

| Defect | Where | Evidence |
| --- | --- | --- |
| `all_stable([])` was treated as pure for opaque conditions | evidence | `propositions_wbtest` "an opaque call is never a pure predicate" fails without the guard |
| `region_compatibility` was proven from equal `"unknown"` strings | evidence | `propositions_wbtest` "equal region kinds prove only kind equality" |
| Candidate-level correctness aggregated observations into a "contract" | evidence | the rewritten "candidate without a transformation" test |
| `graph_excerpt` mutated the stored graph's node map | dataset | "reading a graph excerpt does not rewrite the stored graph" |
| `context_of` matched entries by display text | evidence | exact `EntryId`/node/span verification plus the same-name entry test |
| The dataset id was computed from a file that contained it (circular) | dataset | two-stage `analysis_key`/`dataset_id`, verified by the mutation tests |

## 7. Decisions not taken

- No schema compatibility layer for `rille.analysis/1`: old draft datasets are
  rejected with an explicit message. The format was never released.
- No `NotApplicable` obligation status: unknown with a reason is enough and does
  not need a new enum state.
- No binary search in the paging loop: the page size is bounded and monotonicity
  was not proven.
- The v0.0.3 baseline re-measurement and `moon info` remain `NOT_RUN` (see §3).

## 8. Fixes A–E (round 2 review)

| Fix | Change | Regression test |
| --- | --- | --- |
| A | `inspect` and `inspect_plan` look up graphs by the serialized `entry_id`, never by a missing `entry` string; a missing identity raises instead of defaulting to `""`. | `graph_wbtest` "inspect resolves each occurrence's graph by exact entry identity" |
| B | `inspect` deleted `truncate_to_bytes`; every successful response is checked against the byte budget and one that cannot fit raises `BudgetTooSmall`. | `paging_wbtest` "every inspect view respects the byte budget", "a tiny inspect budget is an explicit error", "inspect byte budgets count UTF-8 bytes" |
| C | `validate_full` builds entry and graph indexes once and verifies every occurrence's entry, declaration, depth, node, span and site; graph package, target, depth and root are checked. | `validation_wbtest` "an occurrence with an altered entry/node/site/span is rejected" |
| D | `validate_metadata` checks the manifest's redundant `source_snapshot_id`, `snapshot.id`, `profile` and `findings_scope` against the decoded source inputs and configuration; the evidence profile is read from the configuration, not the top-level field. | `validation_wbtest` "an altered top-level profile/findings_scope/snapshot id/source_snapshot_id is rejected" |
| E | Candidate identity is the canonical encoding of the snapshot, rule, summary and structured sites (declaration kind included), never `reference()`; it is snapshot-bound. | `dataset_wbtest` "candidate identity encodes the declaration kind, not its reference", "candidate identity binds to the source snapshot" |
