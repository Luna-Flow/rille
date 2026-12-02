# Self-analysis · iteration 001

Rille analyzing Rille: a repeatable `Analyze → Classify → Rewrite → Validate →
Reanalyze` cycle over this repository's own source.

## Layout

- `baseline.json` — the whole-repo `rille.audit/1` document (251 entries across
  12 packages, drawn at depth 1), as printed by `rille audit` over every entry.
- `findings.jsonl` — one JSON object per finding (118), extracted from the
  baseline document: package, entry, rule, status, summary, evidence, sites and
  occurrence spans.
- `classifications.jsonl` — one JSON object per finding, classified by
  `classify.mbtx` (same order as `findings.jsonl`).
- `benchmarks.json` — entry/finding counts by rule.
- `classify.mbtx` — the classification step, run over `findings.jsonl`.

## Regenerating

```sh
moon test --include-skipped --filter "self-analysis*" --deny-warn
moonx run research/self-analysis/001/classify.mbtx
```

The baseline driver lives at `src/cmd/rille/self_analysis_wbtest.mbt` and is
`#skip`ped: it reads the whole tree and writes files, so it runs only on
request.

## Taxonomy

| Class | Meaning |
| --- | --- |
| `ACTIONABLE` | a concrete code change is planned |
| `DEFERRED` | a real repetition, investigated and consciously kept for now |
| `METRIC` | an informational metric ("a metric, not a flaw") |
| `BENIGN` | correct observation, inherent to the mechanical dispatch |
| `ANTI_FP` | the code already defends against this class of false positive |

A finding is also marked `duplicate` when it is the same source node reached
through a depth-1 call expansion rather than through the node's own entry.
