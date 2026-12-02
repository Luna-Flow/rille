# Self-analysis · iteration 001

Rille analyzing Rille: a repeatable `Analyze → Classify → Rewrite → Validate →
Reanalyze` cycle over this repository's own source.

## Layout

Baseline (before any rewrite):

- `baseline.json` — the whole-repo `rille.audit/1` document (251 entries across
  12 packages, drawn at depth 1), as printed by `rille audit` over every entry.
- `findings.jsonl` — one JSON object per finding (118), extracted from the
  baseline document: package, entry, rule, status, summary, evidence, sites and
  occurrence spans.
- `classifications.jsonl` — one JSON object per raw occurrence, classified by
  `classify.mbtx` against `evidence.jsonl` (same order as `findings.jsonl`).
- `methodology.json` — the level counts: raw occurrences, distinct structural
  findings, rule/function groups, opportunities, and any malformed records.
- `evidence.jsonl` — the reviewed classification ledger (separate from the
  classification script; see Taxonomy).
- `benchmarks.json` — entry/finding counts by rule.

After the first rewrite (`Resolver::methods_named` reverse index):

- `after.json`, `after_findings.jsonl`, `after_classifications.jsonl`,
  `after_benchmarks.json` — the same four artifacts regenerated after the
  rewrites (257 entries, 113 findings).
- `differential.json` — the before/after diff by function: what was resolved and
  what was introduced.
- `differential-experiment.json` — the four-combination protocol
  (R0/R1 × S0/S1), pinned commits, configuration and the equivalence conclusion.
- `performance.json` — the old-scan vs new-index benchmark measurements.

Scripts:

- `classify.mbtx` — the classification step, run over a `findings.jsonl`.
- `diff.mbtx` — the differential step, run over `findings.jsonl` and
  `after_findings.jsonl`.

## Regenerating

```sh
moon test --include-skipped --filter "self-analysis*" --deny-warn
moonx run research/self-analysis/001/classify.mbtx
moonx run research/self-analysis/001/diff.mbtx
```

The baseline driver lives at `src/cmd/rille/self_analysis_wbtest.mbt` and is
`#skip`ped: it reads the whole tree and writes files, so it runs only on
request. It overwrites `baseline.json`/`findings.jsonl`/`benchmarks.json` with
the current state; snapshot those into `after_*` before a rewrite to preserve
the baseline.

## Levels

- **Raw occurrences** — the lines of `findings.jsonl` (one per entry that
  reaches a finding).
- **Distinct structural findings** — raw occurrences deduplicated by the
  complete package identity in the site set, the rule and its version.
- **Rule/function groups** — structural findings grouped by `(rule, function)`.
- **Opportunities** — independent engineering changes, each backed by one or
  more reviewed findings.

## Taxonomy

| Class | Meaning |
| --- | --- |
| `ACTIONABLE` | a concrete code change is planned |
| `DEFERRED` | a real repetition, investigated and consciously kept for now |
| `METRIC` | an informational metric ("a metric, not a flaw") |
| `BENIGN` | correct observation, inherent to the mechanical dispatch |
| `ANTI_FP` | the code already defends against this class of false positive |
| `UNKNOWN` | not yet reviewed (the default when `evidence.jsonl` has no entry) |

`evidence.jsonl` is the reviewed ledger: `classify.mbtx` matches each finding by
`(rule, function)` and then by a rule-level wildcard; anything unlisted is
`UNKNOWN`, never guessed. The `validate_report` `similar_branch_shape` case is
an anti-rewrite example, not a structural finding.
