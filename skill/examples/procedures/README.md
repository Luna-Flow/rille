# Procedure probe fixtures

One small module, one independent package per procedure P10–P70. Each package
holds the original code (A), the proposed change (B) where there is one, and
a faulty alternative (F), plus tests whose expected values are written by
hand from the source or come from an independent oracle, never from the code
under test. Each test file shows F differing from the expected value on a
named witness, and a control input on which F does not differ, so the probe
is shown to discriminate. No test in the suite is meant to fail.

```bash
cd skill/examples/procedures
moon test --target native   # also wasm-gc, js, wasm
```

Recorded result (toolchain `moon 0.1.20261126`, `moonc v1.0.0-rc1`): 21 tests,
21 passed, on each of native, wasm-gc, js and wasm; `moon check --target all`
and `moon fmt --check` clean. The logs are in
`evaluation/release-0.0.5/v0.0.5/logs/skill/` (steps 20–25), with the script
that produced them.

## What each package probes

| Package | Procedure | Claim probed | Witness | Boundary / control | Faulty alternative F |
| --- | --- | --- | --- | --- | --- |
| `p10` | P10 | two `ready && enabled` tests can be merged | `(true, true)` | all four valuations for the immutable case; `(true, false)`, `(false, true)` do not separate the mutable case | the merge applied to `twice_mutable`, whose first branch reassigns `ready` |
| `p20` | P20 | the trailing bound `end + k <= n` after a suffix search is redundant | `[1, 2, 1]` / `[1, 2]` with the weaker search | empty text, no match, exact fit, last legal position, repeated suffix update, empty pattern | a search that only promises `from + i < n` (bound necessary); a suffix advance by 1 |
| `p30` | P30 | one private helper can replace the repeated "advance, then store" fragment of two callers | keys `["x", "", "y"]` | no keys; empty key first; no empty key (does not reveal the lost exit) | a helper that stores before advancing; a caller that lost its early return |
| `p40` | P40 | `percent` and `byte` share the law "clamp into [lo, hi]"; `wrap_degrees` is a near-miss | `370` for the near-miss; `x = hi` for F | `lo - 1, lo, hi, hi + 1` per use site; an exhaustive small domain for the law | a helper with an exclusive upper bound |
| `p50` | P50 | the nested `if` can be flattened without losing the short circuit or the common tail | `a = false` | the full path table; `a = true` paths do not reveal the early return | a guard clause that returns before `tail`; a conjunction that tests `a` twice |
| `p60` | P60 | two passes can be fused | `[3, 5]` (length 2, B reads `out[i + 1]`) | empty and one element do not separate them; a dependence-free pair whose result survives fusion but whose effect order does not | the fused loop of the dependent pair |
| `p70` | P70 | the corrected backward scan finds the last index, including index 0 | `[1, 0]`, searching `1` | every array of length 0–4 over `{0, 1}`; matches after index 0 do not reveal the defect | the pre-fix baseline that stops before index 0 (8 of the 93 exhaustive cases expose it) |

## Mutant controls

The suite is also run on copies of the fixtures with one faulty alternative
applied to the code under test (steps 100 of the logs; the copies are
deleted). The unmodified copy passes 21 of 21; every mutant is rejected at
run time, not at compile time:

| Mutant | Change | Failing tests |
| --- | --- | --- |
| `p10-no-reassign` | `ready = false` becomes `ready = ready0` | 2 |
| `p20-advance-one` | `count_guarded` advances by 1 | 1 |
| `p30-reordered` | the helper stores before advancing | 2 |
| `p40-exclusive` | `clamp` treats `hi` as exclusive | 3 |
| `p50-early-return` | the flattening returns before `tail` on `a = false` | 1 |
| `p60-fused` | `two_pass_next` fuses its two loops | 1 |
| `p70-baseline` | the scan stops before index 0 again | 1 |

## What rille reports on this module

`scan --profile evidence` over the module (steps 30–52 of the logs) finds 11
candidates. The ones the procedures use:

- `p10::twice_immutable`, `structural/repeated_condition_text`:
  `predicate_equivalence` proven as current semantic evidence;
  `obligations --kind remove_repeated_condition` is `incomplete` with that one
  row proven and the other four `missing` or `unknown`.
- `p10::twice_mutable`, same rule: `predicate_equivalence` unknown and
  rejected (`no_model`: `ready` is a mutable local), `same_reaching_definition`
  refuted. The merge's refutation comes from the test witness, not from the
  analyzer (`examples/ledger-session.md`).
- `p20::count_guarded`, `structural/deep_nesting`: no evidence records, so the
  `path_unsatisfiable` row of `remove_unreachable_branch` is `missing`; the
  bound argument is P20's manual proof.
- `p50` and `p60` shape candidates: `merge_branches`, `extract_function` and
  `fuse_loops` plans are `incomplete`, the shape candidates' necessary
  `behavior_equivalence` record unknown. The `p60` dependence that breaks
  fusion is visible only in the test.

No plan for any candidate and any of the seven kinds certifies a
transformation (step 52).

## Limits

- The fixtures are small synthetic programs that model a mechanism; they are
  not the repositories the procedures will be used on.
- `p20` models the `replace_all` loop on integer arrays; it does not execute
  Core. Its overflow boundary is not constructible here (array lengths bound
  every sum).
- No timing is recorded; none of the fixtures makes a performance claim.
- `moon fmt` with this toolchain spells `Int` as `Int32` in these files.
