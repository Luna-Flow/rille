# v0.0.4 evaluation

This directory preserves the raw measurements, the recorded hashes and the
adjudication rules for the v0.0.4 comparison. It does not claim statistical
significance: there are two independent fixture corpora and two self-analysis
workloads; MoonBit Core and Floating were not available as pinned checkouts in
this environment and are marked `NOT_RUN`.

Re-run the checks with:

```sh
moonx run evaluation/validate.mbtx           # verify; exit 1 on any error
moonx run evaluation/validate.mbtx --write   # refresh hashes.json first
```

`hashes.json` records the SHA-256 and byte length of every artifact in `raw/`
and of the 78 tool and fixture source files that produced them, so a later run
can tell an edited artifact from a re-measured one. `validation.json` is the
last report.

## Workflows

| Label | Workflow |
| --- | --- |
| R3 | released v0.0.3: `rille audit` on one package with explicit entries |
| R4-U | `rille inventory` -> `rille scan --profile structural` -> bounded `findings` / `inspect` |
| R4-Full | the same workflow with `--profile evidence` |

R3 is measured **twice**: once with the published v0.0.3 binary, built from a
worktree at baseline `a8d0b0f`, and once with the v0.0.4 tree on the same input
with the same flags. The structural rules and thresholds are unchanged, and the
two documents agree line for line except for the producer's `version`,
`commit` and `module_commit` fields; `validate.mbtx` enforces that equality.

## Workloads

| Workload | Root | Revision |
| --- | --- | --- |
| acceptance fixture | `testdata/acceptance/repo` | working tree |
| negative fixture | `testdata/acceptance/negative` | working tree |
| rille self, `inventory` package | `.` | working tree on baseline `a8d0b0f` |
| rille self, `walk` package | `.` | package unchanged since baseline (matched R3 pair) |
| MoonBit Core | — | `NOT_RUN` (no pinned checkout) |
| Floating | — | `NOT_RUN` (no pinned checkout) |

## Matched baseline

| Workload | R3 entries | v0.0.3 bytes | v0.0.4 bytes | Differing lines |
| --- | --- | --- | --- | --- |
| acceptance fixture (`semantics`) | 8 | 13,594 | 13,594 | producer only |
| rille self (`walk`) | 15 | 60,983 | 60,983 | producer only |

Artifacts: `raw/fixture-r3-audit.json` and `raw/rille-r3-audit.json` are the
v0.0.3 binary; `raw/fixture-r3-audit-v004.json` and
`raw/rille-r3-audit-v004.json` are the v0.0.4 tree. The commands are in
[Reproduction](#reproduction).

This is the whole of the baseline comparison that the environment supports:
v0.0.3 had no `inventory`, `scan`, `findings` or `inspect` command, so R4-U and
R4-Full have no baseline row at all, and the released binary was not run for
the self-analysis workloads that did not exist in v0.0.3.

## Measured results

### Acceptance fixture

Inventory: 7 packages, 8 discovered files (6 selected, 2 excluded), 15
declarations, 2 diagnostics; 5 packages complete, 1 partial (parser failure),
1 failed (source files without `moon.pkg`). Accounting violations: none.

| Metric | R3 (`audit`) | R4-U | R4-Full |
| --- | --- | --- | --- |
| Entries requested | 8 | 15 | 15 |
| Complete / partial / failed / not run | 8 / 0 / 0 / 0 | 14 / 1 / 0 / 0 | 14 / 1 / 0 / 0 |
| Raw candidates | 3 | 3 | 3 |
| Deduplicated candidates | 3 | 3 | 3 |
| Proven candidates | not computed | not computed | 1 |
| Refuted candidates | not computed | not computed | 0 |
| Unknown candidates | not computed | not computed | 2 |
| Evidence records proven / refuted / unknown | — | — | 11 / 1 / 6 |
| Necessary obligations | — | — | 7 |
| Stdout bytes | 13,594 | 14,940 | 37,775 |

The evidence row is the required anti-rewrite result:

- `stable_condition` (same `Bool` parameters, same reaching definitions,
  stable values, equivalent finite predicates) — **proven**;
- `changed_state` (the same condition text but a mutable value changes between
  occurrences) — **unknown**, so a rewrite is blocked. The different reaching
  definition is recorded as a refuted *non-necessary* observation, never as a
  value difference: `value_stability` and `same_runtime_value` say only that no
  concrete runtime value difference was established;
- `similar_branches` (same shape and effect categories) — **unknown** for
  behavior equivalence, because equal shapes and equal effect category sets do
  not imply equal behavior.

`unsupported_match` contributes no proof. Unsupported syntax and opaque
predicates are never approximated as Boolean atoms. No candidate in this
workload carries a transformation, so `transformation_correctness` is
`unknown` everywhere — the dataset never equates "the obligations hold" with
"the rewrite is correct".

### Negative fixture

Six functions, each repeating a condition text that a text-only rewrite would
collapse: a value assigned between the occurrences, a shadowed binding, a loop
join, an intervening call that rebinds the value, an opaque predicate, and two
regions whose bindings differ.

| Metric | R4-Full |
| --- | --- |
| Entries requested | 6 |
| Complete / partial / failed / not run | 6 / 0 / 0 / 0 |
| Raw / deduplicated candidates | 7 / 7 |
| Proven / refuted / unknown | 0 / 0 / 7 |
| Evidence proven / refuted / unknown | 22 / 6 / 23 |
| Necessary obligations | 19 |
| Stdout bytes | 94,800 |

Every candidate is blocked by a failed necessary obligation, and
`validate.mbtx` fails if any of them is ever claimed proven. This is the
false-positive corpus the evidence profile is measured against: the join of
all necessary obligations is what makes a rewrite admissible, and no single
textual coincidence is enough.

### Rille self-analysis (`inventory` package)

Inventory of the whole module: 18 packages, 79 discovered files (48 selected,
31 excluded), 758 declarations, no diagnostics.

| Metric | R4-U | R4-Full |
| --- | --- | --- |
| Entries requested | 102 | 102 |
| Complete / partial / failed / not run | 102 / 0 / 0 / 0 | 102 / 0 / 0 / 0 |
| Raw candidates | 15 | 21 |
| Deduplicated candidates | 15 | 15 |
| Proven / refuted / unknown | not computed | 0 / 0 / 15 |
| Evidence proven / refuted / unknown | — | 4 / 0 / 32 |
| Necessary obligations | — | 8 |
| Stdout bytes | 232,702 | 223,104 |

The self-scan's candidates mostly use `match` scrutinees or opaque
comparisons, so their value facts or predicates are `unknown`. They remain
preserved hypotheses; no self-analysis candidate is claimed proven.
Cross-entry deduplication removed 6 of 21 raw candidates (29%) while
preserving every occurrence, and the evidence scan is smaller than the
structural one because each candidate carries its records compactly instead of
repeating them per entry.

## What is and is not measured

Measured from the artifacts:

- inventory and entry coverage, including partial and failed scopes;
- raw and deduplicated candidates;
- candidate judgments, obligation status and evidence judgments;
- tool response bytes;
- accounting invariants, cross-references, dataset and configuration identity,
  and schema validity;
- the matched v0.0.3 / v0.0.4 audit equality.

`NOT_RUN` in this environment:

- wall-clock time to first actionable finding;
- number of model tool calls and logged tokens by phase/cache category;
- cost per verified family;
- peak memory and scan runtime;
- MoonBit Core and Floating workloads;
- a controlled LLM pilot with matched prompts and budgets.

The raw JSON documents are in [`raw/`](raw/). The `*-r4full.json` files are
complete dataset documents (`rille.analysis/1`); the `*-r4u.json` files are
scan documents (`rille.scan/1`); the `*-inventory.json` files are inventory
documents; the four `*-r3-audit*.json` files are audit documents.

## Reproduction

Every command runs from the repository root. A `--profile evidence` scan
without `--out` prints the complete dataset document, which is what the raw
files contain.

```sh
moon run src/cmd/rille -- inventory --module testdata/acceptance/repo
moon run src/cmd/rille -- scan --module testdata/acceptance/repo --profile structural
moon run src/cmd/rille -- scan --module testdata/acceptance/repo --profile evidence
moon run src/cmd/rille -- scan --module testdata/acceptance/negative --profile evidence
moon run src/cmd/rille -- inventory --module .
moon run src/cmd/rille -- scan --module . --package inventory --profile structural
moon run src/cmd/rille -- scan --module . --package inventory --profile evidence
moon run src/cmd/rille -- audit --module testdata/acceptance/repo --package semantics \
  --entry stable_condition --entry changed_state --entry shadowed --entry branch_join \
  --entry external_effect --entry loop_regions --entry similar_branches \
  --entry unsupported_match --depth 1
moon run src/cmd/rille -- audit --module . --package walk --depth 1 \
  --entry DrawError::output --entry Frame::bind --entry Frame::lookup \
  --entry Walker::add --entry Walker::walk_opt --entry Walker::walk \
  --entry Walker::walk_arm --entry exit_of --entry Walker::walk_call \
  --entry Walker::target_of --entry Walker::type_of --entry Walker::call \
  --entry Walker::walk_body --entry draw --entry draw_with
```

The two v0.0.3 documents were produced by the same `audit` commands with the
v0.0.3 tree checked out in a separate worktree (`git worktree add --detach
<dir> a8d0b0f71c9e38b2ab4b1f99cfdf0540d1f8c6f8`), so `--module` pointed at the
same directories.

## Adjudication

- A **verified problem family** requires every necessary obligation of the
  candidate to be `proven`, plus an independent source or test check.
- A **false-positive rewrite recommendation** is a candidate whose necessary
  obligation is `refuted` or `unknown` but which is presented as a proven
  rewrite. Observed in this evaluation: 0, and the negative fixture exists to
  keep it that way.
- Coverage is read from the accounting documents. No candidate is discarded
  to improve yield.
- Unknown candidates are retained and counted; they are never counted as
  verified.
- Failed runs and unavailable measurements are preserved as `NOT_RUN`.

No claim of statistically significant improvement is made from this pilot.
