# Self-analysis tooling

Tracked automation for the `Analyze → Classify → Rewrite → Validate → Reanalyze`
cycle. The raw data it produces goes under `research/` and is gitignored; only
these tools and the compact manifests below are committed.

## Files

- `classify.mbtx` — classifies `research/self-analysis/001/findings.jsonl`
  against `evidence.jsonl`, writes `classifications.jsonl` and
  `methodology.json`. Unlisted findings are `UNKNOWN`.
- `diff.mbtx` — diffs two findings files, writes `differential.json`. Takes the
  before/after source commits as arguments.
- `evidence.jsonl` — the reviewed classification ledger (rule-wide METRIC is
  allowed; everything else must name a specific function).
- `experiment-manifest.json` — the executed four-way experiment
  (R0/R1 × S0/S1) with pinned commits and results.
- `performance-manifest.json` — the scan-vs-index benchmark measurements.

## Reproduction

The driver is `src/cmd/rille/self_analysis_wbtest.mbt` (a skipped test). It
takes two environment variables:

- `RILLE_SELF_ANALYSIS_ROOT` — the module root to analyze (default `.`).
- `RILLE_SELF_ANALYSIS_OUT` — the output directory (default
  `research/self-analysis/001`).

### Analyze

```sh
moon test --include-skipped --filter "self-analysis*" --deny-warn
```

### Classify

```sh
moonx run scripts/self-analysis/classify.mbtx
```

### Four-way experiment (executed, see experiment-manifest.json)

```sh
# R0 = 762598a (linear scan), R1 = 21bf37d (reverse index)
# S0 = 762598a (baseline source), S1 = 21bf37d (current source)
git worktree add --detach /tmp/s0 762598a
cp src/cmd/rille/self_analysis_wbtest.mbt /tmp/s0/src/cmd/rille/

# A00 = R0(S0)
(cd /tmp/s0 && RILLE_SELF_ANALYSIS_ROOT=. \
  RILLE_SELF_ANALYSIS_OUT=$PWD/../rille/research/self-analysis/001/experiment/A00 \
  moon test --include-skipped --filter "self-analysis*" --deny-warn)
# A01 = R0(S1): same, RILLE_SELF_ANALYSIS_ROOT=<repo>
# A10 = R1(S0): in <repo>, RILLE_SELF_ANALYSIS_ROOT=/tmp/s0, OUT=.../A10
# A11 = R1(S1): in <repo>, defaults, OUT=.../A11
```

Results: the normalized finding multisets of A00 and A10 are equal (118
findings each) and those of A01 and A11 are equal (115 findings each) — the
analyzer change is behavior-preserving on both snapshots, and the finding
change comes only from the source change. See `experiment-manifest.json`.

### Benchmark

```sh
moon test --include-skipped --filter "*reverse-index*" --deny-warn
```

See `performance-manifest.json` for the measured numbers.

## Follow-up tasks (not in PR #22)

- Cross-entry finding deduplication in the audit (a shared callee's findings
  repeat once per entry).
- A shared flag-parser for `graph`/`audit` in `args.mbt`, and single-pass
  iteration over `graph.nodes()`/`rows` in the renderers (the `DEFERRED`
  findings).
- Standalone Core and Floating benchmark workloads for the method index.
- Storing the owner directly on a definition so the reverse-index build can
  express inherent-over-trait-impl shadowing in one pass.
