# Self-analysis iteration 001 — report

Rille ran its own structural rules over its own source, classified the
findings against a reviewed ledger, made the changes the findings justified,
and re-analyzed. This documents what it found, what changed and why, and what
it did not change.

## What Rille discovered

The baseline driver (`src/cmd/rille/self_analysis_wbtest.mbt`) enumerates every
entry of every package (12 packages, 251 entries) and runs the five structural
rules over each at depth 1. It recorded **118 raw occurrences**; deduplicating
them by complete package identity, rule version and the site set leaves **48
distinct structural findings** and **46 rule/function groups** (one further
observation, `validate_report`, is an anti-rewrite example, not a structural
finding). The remaining occurrences are the same source node reached through a
depth-1 call expansion as well as through its own entry.

| Rule | Occurrences | Distinct findings | Class |
| --- | --- | --- | --- |
| `structural/deep_nesting` | 61 | metric |
| `structural/similar_loop_shape` | 23 | mostly benign |
| `structural/repeated_condition_text` | 18 | 3 actionable, rest deferred/benign |
| `structural/decision_density` | 14 | metric |
| `structural/similar_branch_shape` | 2 | anti-rewrite |

Classification is ledger-driven (`evidence.jsonl`, applied by `classify.mbtx`;
unlisted findings default to `UNKNOWN`). It reduced the 118 occurrences to 9
actionable, 13 deferred, 72 metric, 22 benign and 2 anti-rewrite.

- **Actionable (9 occurrences, one opportunity)** — the 9 occurrences are the
  three rules firing on `Resolver::methods_named`, reached through three
  entries each; together they represent **one** engineering opportunity: a
  reverse method index.
- **Anti-rewrite (2 occurrences, one example)** — the `if
  finding.belongs_to(subject)` guard in `validate_report` (`src/audit/audit.mbt`),
  reported once as its own entry and once through `RuleSet::run`. The shape
  rule flags it because both branches project to a single call node, but this
  guard is exactly rille's own defense against a cross-snapshot false positive:
  foreign findings are dropped and diagnosed. It is kept and recorded as the
  model of good practice, not an incorrect finding.
- **Deferred (13)** — the `graph`/`audit` flag-parsing loop repeats in
  `parse_args` (`i < rest.length()`, `i + 1 >= rest.length()`,
  `parse_natural(value)`), and the renderers iterate `graph.nodes()`/`rows`
  more than once. Real repetitions, consciously kept.
- **Metric / benign (94)** — `deep_nesting` and `decision_density` report
  themselves as metrics; the shared loop shapes in `walk.mbt`, `lower.mbt` and
  `binders_of_pattern` are inherent to a mechanical dispatch.

## Which changes the findings justified

**`Resolver::methods_named` reverse index.** The method did a full suffix scan
over every `T::name` key — twice, once for inherent methods and once for trait
implementations — on every call. `PackageIndex` now builds
`methods_by_name : Map[String, Array[FnKey]]` once per package (inherent first,
trait impls only where no inherent one shadows them, matching `lookup`), each
bucket pre-sorted; `methods_named` is an expected `O(1 + k)` lookup returning a
defensive copy of the bucket. The two duplicated loops are gone. The old scan
is retained as `Resolver::methods_named_scan`, the differential oracle and
benchmark baseline.

The oracle and the index are proven equivalent, not assumed: the differential
test checks every probe name, generated fixtures (20 types × 5 methods),
inherent/trait-impl shadowing, and that a caller's mutation of a result never
changes the index.

## Structural-only changes (not perf-driven)

- `Node::is_test` / `Node::is_exit` / `Node::is_function` / `Node::kind_name`
  — read-only classifiers that inspect the stored kind directly, instead of
  `Node::kind()` returning a defensive copy just to test one predicate.
- `GraphIndex::local_nodes(id)` — a function's own nodes in pre-order: the
  `Function` node `id` and its subtree with every nested `Function` subtree
  (an expanded callee, recursive or not) skipped by `subtree_end`. Empty for an
  invalid or non-function id. Four of the five structural rules now share it,
  and `own_test_depths` stops at the `Function` boundary instead of comparing
  function names, so a recursive expansion with the same key is no longer
  counted as the caller's own body.

Both are abstractions: they do not change which findings the rules produce for
this code (there is no recursive expansion at depth 1), and the re-analysis
confirms the 113 after-findings are unchanged by them.

## Before / after

| | entries | occurrences | distinct findings | actionable |
| --- | --- | --- | --- | --- |
| baseline | 251 | 118 | 48 | 9 (1 opportunity) |
| after | 257 | 113 | — | 0 |

`differential-experiment.json` pins the axes and the runs. The analyzer change
(R0 → R1) is behavior-preserving — `methods_named == methods_named_scan` and
`local_nodes` excludes callee/recursive subtrees — so the 118 → 113 change is
caused by the source change (S0 → S1), not by the reverse index. The entry
count rises because the rewrites add functions; none of the added functions
produces a finding.

## Performance

`src/resolve/resolve_test.mbt` (skipped; `moon test --include-skipped --filter
"*reverse-index*"`) times `methods_named_scan` and `methods_named` in one
harness, over 2000 warm queries per case, three repetitions, recorded in
`performance.json` (backend `native`):

| size | cold build | dense (scan/index) | sparse (scan/index) | missing (scan/index) |
| --- | --- | --- | --- | --- |
| 50 | 82 ms | 8 / 0 ms | 4 / 0 ms | 3 / 1 ms |
| 200 | 289 ms | 21 / 1 ms | 11 / 0 ms | 11 / 0 ms |
| 800 | 866 ms | 83 / 4 ms | 44 / 0 ms | 43 / 0 ms |

The scan grows linearly with package size; the index is flat. Memory overhead
is one array per distinct method name plus one `FnKey` reference per definition
(`O(total method definitions)`). Break-even is about one query: the one-time
build costs about one linear scan. Core and Floating workloads are `NOT_RUN`:
no such benchmark corpus is wired into this repository.

## Independent validation

- `moon check --target all --deny-warn` — clean.
- `moon test --deny-warn` — **115 passed**.
- The re-analysis is produced by the same driver, so baseline and after are
  comparable by construction.

## Limitations

- **Depth 1.** Expanded callees are drawn one level deep; deeper structure is
  attributed to the entry, not to the callee that owns it.
- **Cross-entry duplication.** 48 distinct findings became 118 occurrences. The
  audit reports per entry and never deduplicates across entries (the snapshot
  key includes the entry), so a shared callee's findings repeat. Worth
  addressing in a later iteration.
- **Coarse timing.** The benchmark is wall-clock and includes parsing; the cold
  build includes reading and parsing the synthetic package.
- **No standalone Core/Floating corpus.** Those workloads are marked `NOT_RUN`.

## S07 implications

- The **deferred** repetitions are the natural next targets: a shared
  flag-parser for `graph`/`audit` in `args.mbt`, and single-pass iteration over
  `graph.nodes()`/`rows` in the renderers. Measure before adopting.
- Deduplicate findings across entries (by site) so the audit stops repeating a
  shared callee's findings once per entry.
- The reverse-index build still has the two-pass inherent/impls shape; storing
  the owner directly on the definition would let one pass express the same
  shadowing.
