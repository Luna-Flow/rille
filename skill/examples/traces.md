# Worked gate traces

One trace per procedure, through the gate state machine of
[`references/gates.md`](../references/gates.md). Each row is one gate record
(input and expected value are left implicit where the gate's row in
`gates.md` states them). Every observed value comes from an executed run:
the procedure fixtures ([`procedures/`](procedures/README.md), tests run on
native, wasm-gc, js and wasm), the logged commands in
`evaluation/release-0.0.5/v0.0.5/logs/skill/` (cited as "step N"), or the Core
recovery run in `evaluation/release-0.0.5/v0.0.5/logs/core-recovery/`. Each
trace has a main branch and a reject or defer branch. Mode for all of them:
audit, so no production source is patched; G4 and G5 are shown where the
fixture contains both the original and the change, as an experiment on the
fixture.

## P01

Scope: the fixture module, target native.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G0 | `rille_run readonly help`; record revision and dirty state | help lists `obligations`, `coverage`, `ledger`; revision recorded, tree clean | pass | G1 | steps 01, 04, 05 |
| G1 | `rille_run artifact scan … --out "$DB" --format summary`; `rille_run query validate`; `rille_run query coverage` | 38 entries, all complete; `complete_claim: complete_known_scope`; 11 candidates; `ok: true` | pass | G2 | steps 31–33 (one G2 per candidate) |
| G3 (defer branch, `p20::count_guarded` deep_nesting candidate, after G1 and G2) | `rille_run query obligations --id <candidate> --kind remove_unreachable_branch`; no manual proof attempted in this pass | `path_unsatisfiable` row `missing`: no record states it (deep_nesting gets no evidence records) | fail: a required obligation stays unknown | `deferred` (the ledger note names the missing proof) | steps 46, 94 |

Recovery branch on a real workload (Core `889712cf`, `builtin`, native, before
exact root identity): 86 entries failed. P01 §B re-selected each by its exact
selector on the same snapshot: 47 drew their own declaration after the fix;
39 were refused (exit 2) because the declaration's `#cfg` does not hold for
native, so the gap is recorded as "not built for this target", not as a
failure of the analysis (`core-recovery/recovery-entries.json`).

## P02

Claim under test: P10's merge of `twice_mutable`.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G3 | probe `(true, false)` and `(false, true)` against `twice_mutable` and `merged` | both return the same result and trace on these inputs | fail: the probe does not discriminate the faulty alternative | G3 (repair the probe) | `p10` README row: these valuations do not separate the mutable case |
| G3 | probe `(true, true)` | `twice_mutable` 1 with trace `[a]`; `merged` 3 with `[a, b]` | pass: the probe discriminates; the claim is refuted | `rejected` (the P10 reject branch) | `p10_test.mbt` "the merge is a faulty alternative for the mutable case"; step 84 |

## P10

Claim: in `p10::twice_immutable` the two `ready && enabled` tests can be
merged into one, preserving result and trace.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G0 | as P01 | pinned build, revision, native | pass | G1 | steps 01, 04 |
| G1 | `rille_run query findings --format compact --with-evidence --rule structural/repeated_condition_text`; read the source | exact sites `p10::twice_immutable#body0`, `#body1`; the parameters are immutable Bools | pass | G2 | step 37; `p10.mbt` |
| G2 | write the claim and the rewrite (`p10::merged`); `rille_run query obligations --kind remove_repeated_condition` | plan `incomplete`: `predicate_equivalence` proven (`current_semantic_evidence`); `path_execution_preserved` and `evaluation_effects_preserved` `missing`, `value_stability_interval` and `evaluation_order_preserved` `unknown` | pass (claim and obligations written) | G3 | step 42 |
| G3 | exhaustive probe of the four valuations for result and trace | `merged` equals `twice_immutable` on all four | pass: the finite domain is covered, and the result and trace comparison resolves the four open rows for this claim (both tests run on the same path, read immutable parameters, have no effects of their own, and the trace shows the bodies' order) | `supported_not_applied` (audit) | `p10_test.mbt` "immutable: the merge preserves result and trace on all valuations"; steps 89–92 (`proven`, `actionable`, `agent_submitted`) |

Reject branch: the same claim for `p10::twice_mutable`. G2: the plan's
`predicate_equivalence` is `unknown` and rejected (`no_model`: `ready` is a
mutable local), `same_reaching_definition` refuted (step 43). G3: the
discriminating probe of P02 gives the witness `(true, true)`. Result: fail,
next `rejected`; the witness is recorded as a structured counterexample and
the reaching-definition record only as `inconclusive` (steps 83–88). A
citation of the rejected `predicate_equivalence` record as `supports` is
refused by the ledger (step 86).

## P20

Claim: in `p20::count_guarded` the trailing check `end + k <= n` is redundant
when the search is `find_full`.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G1 | read `count_guarded`, `find_full` and its contract | contract: a returned `i` has `from + i + k <= n` | pass | G2 | `p20.mbt` |
| G2 | claim, rewrite `count_unguarded`; `rille_run query obligations --kind remove_unreachable_branch` on the deep_nesting candidate | `path_unsatisfiable` row `missing` (no records for deep_nesting) | pass (obligations written; the proof is manual) | G3 | step 46 |
| G3 | source proof from the contract (initialization, preservation over the suffix update) and the boundary table: empty text, no match, exact fit, last legal position, repeated suffix update, overlapping occurrences, empty pattern | `count_guarded` and `count_unguarded` agree on all eight cases | pass | `supported_not_applied` | `p20_test.mbt` "with the full-match search the bound is redundant" |

Reject branch: the same claim with `find_head`, whose contract gives only
`from + i < n`. G3 witness: text `[1, 2, 1]`, pattern `[1, 2]`: guarded 1,
unguarded 2. Result: fail, next `rejected` for that search ("with the weaker
search the bound is necessary"). The regression also detects a suffix advance
by 1 on `[1, 1, 1]` / `[1, 1]` (mutant `p20-advance-one`, step 100).

## P30

Claim: one private helper can replace the "advance, then store" fragment of
both callers.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G1 | read both callers; align the fragments | same order (advance, then store); different exits (one stops at an empty key, one skips it) | pass | G2 | `p30.mbt` |
| G2 | claim; helper contract: advances, then stores, returns nothing; each caller keeps its own exit | `rille_run query obligations --kind extract_function` is not run: no `p30` candidate (the fragment is below the shape rules' threshold), so the manual checklist applies | pass | G3 | step 31 (`by_package`: candidates only in `p10`, `p20`, `p50`, `p60`) |
| G3 | trace both callers before and after on keys `["x", "", "y"]` | traces equal, each caller's exit preserved | pass | `supported_not_applied` | `p30_test.mbt` "both callers keep their exit and effect order after extraction" |

Reject branch: a helper that stores before advancing. G3 on the same keys:
the trace order differs. Result: fail, next `rejected` ("a reordered helper is
detected by the trace"; mutant `p30-reordered`, step 100). A caller that lost
its early return differs only on the witness with the empty key in the middle;
the control without an empty key does not reveal it.

## P40

Claim: `percent` and `byte` share the law "clamp into `[lo, hi]`", and one
helper `clamp(x, lo, hi)` serves both.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G1 | read the two use sites and the nearby `wrap_degrees` | two clamps; one wrap | pass | G2 | `p40.mbt` |
| G2 | variation matrix; law; no `abstraction_design` kind exists, so the checklist is manual | law stated; `wrap_degrees` marked as the near-miss | pass | G3 | P40 step 3 |
| G3 | each use site at `lo - 1`, `lo`, `hi`, `hi + 1`; the law on a small exhaustive domain | both use sites unchanged at every boundary; the law holds | pass | `supported_not_applied` | `p40_test.mbt` "both use sites keep their results at every boundary", "the helper obeys its law on a small exhaustive domain" |

Reject branches: including `wrap_degrees` in the abstraction fails the law at
`370` (`rejected`, "the near-miss does not obey the law"); a helper with an
exclusive upper bound fails at `x = hi` (`rejected`, mutant `p40-exclusive`).

## P50

Claim: `if a { if b { X } else { Y } } else { Z }; tail` can be flattened
without losing the short circuit or the common tail.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G1 | read the nesting; list paths | three paths; `b` is not evaluated when `a` is false; `tail` on every path | pass | G2 | `p50.mbt` |
| G2 | claim; flattened form; `rille_run query obligations --kind merge_branches` on the `p50::nested` similar_branch_shape candidate | plan `incomplete`: five rows `missing`, `evaluation_order_preserved` `unknown`; none is discharged by the analyzer | pass | G3 | step 47 |
| G3 | trace all paths for evaluations, leaf and tail | equal on every path, including no `b` evaluation on `a = false` | pass | `supported_not_applied` | `p50_test.mbt` "the flattening keeps every path, short circuit and the tail" |

Reject branches: a guard clause that returns before `tail` on `a = false`
(`rejected`, mutant `p50-early-return`); a conjunction that evaluates `a`
twice, detected by the evaluation count (`rejected`).

## P60

Claim: the two passes of `two_pass_next` can be fused.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G1 | read both loops; record domains and dependences | B reads `out[i + 1]`, written by A | pass | G2 | `p60.mbt` |
| G2 | claim; fused form; no similar_loop_shape candidate covers `two_pass_next` (its candidate is `repeated_condition_text`), so the `fuse_loops` checklist is applied by hand | obligations written: domain, dependence/alias freedom, exits, exceptions, observable order | pass | G3 | step 36 (the candidate list) |
| G3 | output and trace on `[]`, `[3]`, `[3, 5]` | `[3, 5]`: two passes `[16, 10]`, fused `[6, 10]` | fail: counterexample | `rejected` | `p60_test.mbt` "a forward dependence breaks fusion at length 2"; mutant `p60-fused` |

Narrow-then-defer branch: the dependence-free pair `two_pass_same`, which has the similar_loop_shape candidate. G2: `rille_run query obligations --db <dir> --id <candidate> --kind fuse_loops` is `incomplete`, four rows `missing` and `observable_order_preserved` `unknown` (step 49). G3: the
outputs agree on all four inputs, but the effect order changes from two
elements on (`A0, B0, A1, B1`). The claim "fusion preserves output and trace"
fails, so it returns to G2 once, narrowed to "fusion preserves output". That
narrowed claim is useful only if the contract says the effect order is not
observable; the fixture states no such contract, so the required obligation
stays unknown: `deferred`, missing evidence "a contract statement that the
order of A and B effects is unobservable".

## P70

Claim: `last_index_before_fix` misses a match at index 0.

| Gate | Action | Observed | Result | Next | Evidence |
| --- | --- | --- | --- | --- | --- |
| G0 | pin toolchain and targets; read the contract (the last index of `x`) | recorded | pass | G1 | step 03 |
| G1 | read the backward loop | the loop condition is `i > 0` | pass | G2 | `p70.mbt` |
| G2 | claim: for `[1, 0]` and `1` the expected result is `Some(0)`; rewrite: `i >= 0` | written | pass | G3 | — |
| G3 | an oracle written independently of the code; baseline on the witness | oracle `Some(0)`; baseline `None` | pass (the defect is reproduced) | G4 | `p70_test.mbt` "the oracle states the witness independently", "the baseline fails the same oracle on the witness only" |
| G4 | the correction `last_index` | one condition changed | pass | G5 | `p70.mbt` |
| G5 | exhaustive comparison with the oracle: every array of length 0–4 over `{0, 1}`, searching 0, 1 and 2 (93 cases) on four targets | the correction agrees on all 93; the baseline differs on exactly the 8 whose only match is at index 0 | pass | `accepted` | "regression: the corrected scan agrees with the oracle exhaustively"; steps 20 and 100 (`p70-baseline` rejected) |

Non-discriminating branch: probing the baseline with `[0, 1]` or `[0, 0]`
agrees with the oracle, so it would accept the defective scan; such a probe
stays in G3 until the witness with the only match at index 0 is used. A
performance claim about the correction would be `deferred` as unmeasured: no
benchmark was run.
