# v0.0.4 evaluation

This directory preserves the raw measurements and the adjudication rules for
the v0.0.4 comparison. It does not claim statistical significance: there is
one independent fixture corpus and one self-analysis workload; MoonBit Core
and Floating were not available as pinned checkouts in this environment and
are marked `NOT_RUN`.

## Workflows

| Label | Workflow |
| --- | --- |
| R3 | released v0.0.3: `rille audit` on one package with all entries |
| R4-U | `rille inventory` -> `rille scan --profile structural` -> bounded `findings` / `inspect` |
| R4-Full | the same workflow with `--profile evidence` |

R3's structural rules and thresholds are unchanged in v0.0.4. The measured
R3 row is the current `audit` command, which is v0.0.3's batch semantics; the
exact released binary was not run separately.

## Workloads

| Workload | Root | Revision |
| --- | --- | --- |
| acceptance fixture | `testdata/acceptance/repo` | working tree |
| rille self (`inventory` package) | `.` | working tree on baseline `a8d0b0f` |
| MoonBit Core | — | `NOT_RUN` (no pinned checkout) |
| Floating | — | `NOT_RUN` (no pinned checkout) |

## Measured results

### Acceptance fixture

Inventory: 7 packages, 8 discovered files, 6 selected, 2 excluded, 15
declarations, 2 diagnostics; 5 packages complete, 1 partial (parser failure),
1 failed (source files without `moon.pkg`). Accounting violations: none.

| Metric | R3 (`audit`) | R4-U | R4-Full |
| --- | --- | --- | --- |
| Entries requested | 8 | 15 | 15 |
| Complete / partial / failed / not run | 8 / 0 / 0 / 0 | 14 / 1 / 0 / 0 | 14 / 1 / 0 / 0 |
| Raw candidates | 3 | 3 | 3 |
| Deduplicated candidates | 3 | 3 | 3 |
| Proven candidates | not computed | not computed | 1 |
| Refuted candidates | not computed | not computed | 1 |
| Unknown candidates | 3 | 3 | 1 |
| Evidence records proven / refuted / unknown | — | — | 12 / 3 / 3 |
| Necessary obligations | — | — | 7 |
| Stdout bytes | 13,594 | 14,940 | 28,011 |

The evidence row is the required anti-rewrite result:

- `stable_condition` (same `Bool` parameters, same reaching definitions,
  stable values, equivalent finite predicates) — **proven**;
- `changed_state` (the same condition text but a mutable value changes
  between occurrences) — **refuted**, so a rewrite is blocked;
- `similar_branches` (same shape and effect categories) — **unknown** for
  behavior equivalence, because equal shapes and equal effect category sets
  do not imply equal behavior.

`unsupported_match` contributes no proof. Unsupported syntax and opaque
predicates are never approximated as Boolean atoms.

### Rille self-analysis (`inventory` package)

Inventory of the whole module: 18 packages, 77 discovered files, 48 selected,
29 excluded, 712 declarations, no diagnostics.

| Metric | R4-U | R4-Full |
| --- | --- | --- |
| Entries requested | 99 | 99 |
| Complete / partial / failed / not run | 99 / 0 / 0 / 0 | 99 / 0 / 0 / 0 |
| Raw candidates | 14 | 19 |
| Deduplicated candidates | 14 | 14 |
| Proven / refuted / unknown | not computed | 0 / 0 / 14 |
| Evidence proven / refuted / unknown | — | 4 / 0 / 30 |
| Necessary obligations | — | 8 |
| Stdout bytes | 226,944 | 167,277 |

The self-scan's repeated-condition candidates mostly use `match` scrutinees
or opaque comparisons, so their value facts or predicates are `unknown`.
They remain preserved hypotheses; no self-analysis candidate is claimed
proven. Cross-entry deduplication removed 5 of 19 raw candidates (26%) while
preserving every occurrence.

## What is and is not measured

Measured from the artifacts:

- inventory and entry coverage, including partial and failed scopes;
- raw and deduplicated candidates;
- candidate judgments and evidence judgments;
- tool response bytes;
- accounting invariants and schema validity.

`NOT_RUN` in this environment:

- wall-clock time to first actionable finding;
- number of model tool calls and logged tokens by phase/cache category;
- cost per verified family;
- peak memory and scan runtime;
- MoonBit Core and Floating workloads;
- a controlled LLM pilot with matched prompts and budgets.

The raw JSON documents are in [`raw/`](raw/). `raw/fixture-r4full.json` and
`raw/rille-r4full.json` are complete dataset documents; the other files are
scan or audit documents.

## Adjudication

- A **verified problem family** requires every necessary obligation of the
  candidate to be `proven`, plus an independent source or test check.
- A **false-positive rewrite recommendation** is a candidate whose necessary
  obligation is `refuted` or `unknown` but which is presented as a proven
  rewrite. Observed in this evaluation: 0.
- Coverage is read from the accounting documents. No candidate is discarded
  to improve yield.
- Unknown candidates are retained and counted; they are never counted as
  verified.
- Failed runs and unavailable measurements are preserved as `NOT_RUN`.

No claim of statistically significant improvement is made from this pilot.
