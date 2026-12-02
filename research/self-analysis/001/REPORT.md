# Self-analysis iteration 001 — report

Rille ran its own structural rules over its own source, classified the
findings, made the changes the findings justified, and re-analyzed. This
documents what it found, what changed and why, and what it did not change.

## What Rille discovered

The baseline driver (`src/cmd/rille/self_analysis_wbtest.mbt`) enumerates every
entry of every package (12 packages, 251 entries) and runs the five structural
rules over each at depth 1. It recorded 118 findings across 49 distinct source
issues; the rest are the same source node reached through a depth-1 call
expansion as well as through its own entry.

| Rule | Findings (baseline) | Class |
| --- | --- | --- |
| `structural/deep_nesting` | 61 | metric |
| `structural/similar_loop_shape` | 23 | mostly benign |
| `structural/repeated_condition_text` | 18 | 3 actionable, rest deferred/benign |
| `structural/decision_density` | 14 | metric |
| `structural/similar_branch_shape` | 2 | anti-FP |

Classification (in `classifications.jsonl`) reduced the 118 findings to 9
actionable, 13 deferred, 72 metric, 22 benign, 2 anti-FP.

- **Actionable (9)** — every one pointed at `Resolver::methods_named`
  (`src/resolve/resolve.mbt:351`): the two `for d in defs` scans repeated the
  same condition, shared a body shape, and nested two tests deep.
- **Anti-FP (2)** — the same `if finding.belongs_to(subject)` guard in
  `validate_report` (`src/audit/audit.mbt:388`), reported once as its own entry
  and once through `RuleSet::run`. Both branches project to a single call node,
  so the shape rule flags them; but this guard is exactly rille's own defense
  against a cross-snapshot false positive (foreign findings are dropped and
  diagnosed). Kept, and recorded as the model of good practice.
- **Deferred (13)** — the `graph`/`audit` flag-parsing loop repeats in
  `parse_args` (`i < rest.length()`, `i + 1 >= rest.length()`,
  `parse_natural(value)`), and the renderers iterate `graph.nodes()`/`rows`
  more than once. Real repetitions, consciously kept (see below).
- **Metric / benign (96)** — `deep_nesting` and `decision_density` report
  themselves as metrics; the shared loop shapes in `walk.mbt`, `lower.mbt` and
  `binders_of_pattern` are inherent to a mechanical dispatch.

## Which changes the findings justified

One change was adopted on the strength of the findings and its benchmark:

**`Resolver::methods_named` reverse index** (`08f1504`). The method did a full
suffix scan over every `T::name` key — twice, once for inherent methods and
once for trait implementations — on every call. `PackageIndex` now builds
`methods_by_name : Map[String, Array[Definition]]` once per package (inherent
first, trait impls only where no inherent one shadows them, matching `lookup`),
and `methods_named` is an `O(1)` lookup. The two duplicated loops are gone.

The old scan is retained as `scan_methods_named` in `resolve_wbtest.mbt` as the
differential oracle, so the index is proven equivalent rather than assumed.

## Structural-only changes (not perf-driven)

Two refactors improve clarity and remove redundant defensive copies without
changing any output (`e7ee155`):

- `Node::is_test` / `Node::is_exit` / `Node::kind_name` — read-only classifiers
  that inspect the stored kind directly, instead of `Node::kind()` returning a
  defensive copy just to test one predicate. Used by the renderer and the
  structural rules where they only classify.
- `GraphIndex::local_nodes(function)` — the "function's own nodes" query: the
  function's subtree with expanded-callee nodes (whose site belongs to another
  function) excluded. Four of the five structural rules now share it instead of
  repeating the `site.function == key` filter.

Both are abstractions: they do not change which findings the rules produce, and
the re-analysis confirms it (the 113 findings after are the same 113 as after
the reverse index alone).

## Before / after

| | entries | findings | discoveries | actionable |
| --- | --- | --- | --- | --- |
| baseline | 251 | 118 | 49 | 9 |
| after | 257 | 113 | 46 | 0 |

`differential.json` keys discoveries by `(rule, function)`:

- **resolved** — `repeated_condition_text`, `similar_loop_shape` and
  `deep_nesting` on `Resolver::methods_named`.
- **introduced** — `repeated_condition_text` and `deep_nesting` on
  `reverse_method_index` (the build's inherent-then-impls loops; benign — the
  two passes encode the shadowing rule and now run once per package, not per
  query).

The entry count rises because the rewrites add functions; none of the added
functions produces a finding.

### Benchmark

`resolve_test.mbt` (skipped; run with `moon test --include-skipped --filter
"*reverse-index*"`) times the new index over a package of 200 methods:

- cold: parse + build + first query — **169 ms**
- cached queries — **34 ms for 10 000, ≈ 3.4 µs each**

The replaced scan was `O(K)` per query over the package's method keys; the
index is `O(1)` per query after a one-time `O(K)` build. The win is asymptotic
and removes the duplicated scan; for rille's own small packages the absolute
difference is small.

## Independent validation

- `moon check --target all --deny-warn` — clean.
- `moon test --deny-warn` — **110 passed** (108 before; the two new differential
  tests are the delta).
- The differential test checks `methods_named == scan_methods_named` over every
  probe name, including inherent/trait-impl shadowing, free functions, missing
  names and the empty name.
- The re-analysis is produced by the same driver, so baseline and after are
  comparable by construction.

## Limitations

- **Depth 1.** Expanded callees are drawn one level deep; deeper structure is
  attributed to the entry, not to the callee that owns it. This is also why one
  source issue becomes several findings (once per entry that expands it).
- **Cross-entry duplication.** 49 discoveries became 118 findings. The audit
  reports per entry and never deduplicates across entries (the snapshot key
  includes the entry), so `rille audit` over many entries repeats a shared
  callee's findings. Worth addressing in a later iteration.
- **Function-keyed diff.** The differential keys by `(rule, function)`, so it
  is robust to line shifts but does not surface a within-function severity
  change (for example `2 tests` becoming `1 tests`) — that shows as "kept".
- **Coarse timing.** The benchmark is wall-clock and includes parsing; the old
  scan is compared analytically rather than side-by-side in one harness.

## S07 implications

- The **deferred** repetitions are the natural next targets: a shared
  flag-parser for `graph`/`audit` in `args.mbt`, and single-pass iteration over
  `graph.nodes()`/`rows` in the renderers. Measure before adopting — they may
  be clearer as-is.
- Deduplicate findings across entries (by site or snapshot) so the audit stops
  repeating a shared callee's findings once per entry.
- The reverse-index build still has the two-pass inherent/impls shape; storing
  the owner directly on the definition would let one pass express the same
  shadowing.
