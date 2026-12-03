# Recovery of the Core entries that failed before exact root identity

Workload: `moonbitlang/core` at `889712cf` (tree `7ac46564…`, checked in
step 110 of [`../skill/`](../skill/SUMMARY)), package `builtin`, target
`native`, profile `evidence`, the same command before and after:

```bash
rille.exe scan --module <scratch>/core889 --package builtin --target native \
  --profile evidence --out <db> --format summary
```

"Before" is the release build of `d243d96` (the binary was kept as
`rille-before.exe`); "after" is the release build of the commit that adds
this directory. Both datasets pass `validate` (`ok: true`). They are 18 MB
each and are not committed; their identities are recorded here:

| | Dataset | SHA-256 over every file (sorted) |
| --- | --- | --- |
| before | `dataset-7598177d…18c8` | `daa3d8c6…6d2e66d` |
| after | `dataset-810e4427…127d` | `d42c2ffa…6cc3cc` |

The source snapshot is the same in both
(`snapshot-1bb3701c…3688a`), so every exact selector of the old dataset
applies to the new one unchanged.

## Result

| | Before | After |
| --- | --- | --- |
| Selected entries | 1,320 | 1,274 |
| Complete | 1,234 | 1,274 |
| Failed | 86 | 0 |
| `target_excluded_declaration` diagnostics (`builtin`) | — | 51 |
| Candidates | 127 | 147 |

The 46 selected entries fewer are not hidden failures. Every one of them is
a declaration whose item-level `#cfg` does not hold for `native`, so it is
not built for this target and is no longer an entry; each is now recorded as
a `target_excluded_declaration` diagnostic with its `#cfg` text
([`dropped-entries.json`](dropped-entries.json): 46 of 46 matched to their
diagnostic). Of those 46, 39 were among the 86 failures and 7 had been
counted as complete, drawn by name for a target they are not built for (five
`#cfg(target="wasm")` SIMD helpers, one `#cfg(target="js")` method, one
`#cfg(any(target="js", target="wasm-gc"))` function). The other 5 of the 51
excluded `builtin` declarations have no body and were never entries.

## The 86 failed entries

Per entry, with every field the closure asks for:
[`recovery-entries.json`](recovery-entries.json) (`declaration_identity`,
`selector`, `old_status`, `old_reason`, `new_status`, `new_reason`,
`root_matches`, `finding_count`, `resolution_stage`, `semantic_stage`, and the
exact-selector retry).

| Old reason | Count | Now complete | Now not an entry |
| --- | --- | --- | --- |
| two or more definitions of the name (ambiguous) | 81 | 42 | 39 |
| the drawn graph belonged to another declaration | 4 | 4 | 0 |
| the entry was an extern stub | 1 | 1 | 0 |
| **total** | **86** | **47** | **39** |

- **47 complete.** The root of every graph has the span of its own
  declaration (47 of 47). Re-scanned alone with its exact
  `--declaration-id` selector, each gives one complete entry with the same
  entry id and a matching root (47 of 47). Resolution stage: 44 `partial`
  (calls the analyzer leaves unresolved, as before), 3 `complete`; semantic
  stage `complete` for all 47. 14 of them own candidates (21 in all).
- **39 not an entry.** Each one's `#cfg` excludes `native`. The exact selector
  is refused with exit 2: ``file `…` is excluded: the declaration's #cfg(…)
  does not hold for this target`` (39 of 39). The old "N definitions of" came
  from the per-target variants of one function in one file.
- **The 4 wrong-graph impls** (`Byte`, `UInt16`, `Double`, `StringBuilder`
  `::to_string`, `kind=impl`): name lookup prefers an inherent method, so the
  impl's entry was drawn from the method's body and the ownership check
  refused it. Each is now drawn from its own body.
- **The extern case** (`Error::to_string`, `kind=impl`,
  `builtin/error.mbt:20`): line 17 declares an inherent intrinsic stub
  `pub fn Error::to_string(self : Error) -> String = "%error.to_string"`, and
  line 20 is `impl Show for Error with fn to_string(self)`, whose body calls
  it. Name lookup chose the inherent stub, so the impl was refused as "an
  extern stub". It is now drawn from its own body; its call to the stub stays
  unresolved as `extern_stub`. The test "an impl is not refused because an
  inherent stub shares its name" in `src/scan/exact_root_wbtest.mbt` has the
  same shape.

## Candidates and evidence

[`distribution.json`](distribution.json),
[`evidence-diff.json`](evidence-diff.json):

- 126 candidates have the same id before and after. 1 candidate is gone: a
  `similar_loop_shape` owned by a target-excluded SIMD helper. 21 are new,
  every one owned by a recovered entry (10 `deep_nesting`, 3
  `decision_density`, 3 `similar_branch_shape`, 5
  `repeated_condition_text`). No candidate changed or appeared for any other
  reason.
- Of the 55 unchanged candidates that carry evidence, 47 have byte-identical
  records (ignoring the dataset id). The other 8 have the same propositions,
  subjects, judgments and necessity; only their per-occurrence details and
  record ids differ, because recovered entries now expand the same helpers at
  depth 1 (extra occurrences, all from recovered entries) and two
  target-excluded entries no longer do (10 occurrences fewer for two
  candidates, all from those entries).
- Totals: evidence proven 78 → 97, refuted 9 → 13, unknown 387 → 454,
  necessary 47 → 55; candidates proven 0 → 0, refuted 0 → 0.

## Limitation

Call resolution by name is unchanged: a call to a name with several
definitions for the target is unresolved as `ambiguous`. Exact identity
applies to the selected roots and to site ownership, not to callees.

## Files

| File | Content |
| --- | --- |
| `before-scan.json`, `after-scan.json` | the scan summaries |
| `before-failed.json` | the 86 failed entries of the old dataset, exported with `coverage --status failed` |
| `recovery-entries.json` | one record per old failed entry |
| `recovery-summary.json` | the counts above |
| `dropped-entries.json` | the 46 entries no longer selected, each with its exclusion |
| `builtin-target-excluded.json` | the 51 `builtin` exclusion diagnostics |
| `distribution.json`, `evidence-diff.json` | candidate and evidence comparison |
| `scripts/` | the scripts that produced them (`python3 <script> <scratch>`) |
