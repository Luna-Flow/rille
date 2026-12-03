# P02 — Minimum distinguishing probe (MDP)

**Entry:** one claim and suspected mechanism. **Exit:** reproducible distinguishing input plus an oracle adequate for that claim, or a documented unresolved result. A probe is not automatically a proof; its purpose is to distinguish hypotheses at minimum cost.

## 1. Define the experiment before writing a test

1. Write property `P(x, s, trace)` with input x, initial state s, and the relevant observable trace. Name old implementation A, suspected faulty alternative F, and proposed patch B (if any). Do not let A alone define expected behavior in a bug-fix task. Read the contract first.
2. Choose the cheapest adequate oracle: exact contract/source deduction for a local fact; small exhaustive table for finite Boolean partitions; independent linear/reference algorithm or known expected values for behavior; instrumented trace for order/count/state; compile probe for types/control; paired benchmark for performance. Existing tests only settle their own cases. Use A as a behavior preservation reference only when it is an accepted baseline and the claim is preservation, not correctness of A.
3. Derive the discriminating condition: find an input satisfying the suspected path and violating the proposed property or making A and F differ. For a removed check, find a path where it could be false. For hoisting, find a path that skips the original check, or changes its dependency. For extraction, find a capture/exit/alias difference. For an invariant, find an initialization or preservation failure. If a source proof shows such a witness cannot exist under explicit assumptions, record the proof instead of manufacturing one.
4. Minimize: fix irrelevant parameters at ordinary valid values, choose one operation/call, smallest data structure, shortest path prefix, smallest number of iterations and mutations that still distinguish hypotheses. Re-run after each reduction. Keep the actual initial state, not just input parameters. Preserve the contract domain; malformed input is valid only if the API permits it or the claim explicitly concerns it.
5. Record what should happen BEFORE running A or B. If expected is not known, classify as contract unresolved. A vs B disagreement alone does not prove A or B wrong.

## 2. Mandatory control matrix

| Control | Construction | Failure branch |
| --- | --- | --- |
| Witness | smallest case reaching the suspected behavior | not reached -> instrument or change input |
| Adjacent boundary | one value/path on either side; e.g. n-1,n,n+1 where legal | oracle disagreement -> fix contract or probe |
| Negative/control path | same input shape with one discriminating predicate flipped | both paths identical when should differ -> probe invalid |
| Faulty alternative | deliberately wrong local variant or known bad expected result, checked in isolation | test accepts known-bad behavior -> reject oracle |
| Baseline | unmodified exact revision, same target/toolchain | existing failure -> record; do not blame patch |
| Patched | same probe, same initial state and target | unexplained difference -> reject patch |

The faulty-alternative control must demonstrate discrimination, not merely assert that `1 != 2`. It may be a scratch mutant, a deliberately wrong reference result on the chosen witness, or a mathematically shown difference with independently checked expected values. Do not leave a mutant in production.

## 3. Select witness by mechanism

| Mechanism | Start with |
| --- | --- |
| Boolean predicate | 0 variables -> 1 valuation; k small -> all 2^k valuations, including all false/true. If comparing under path, evaluate reachability separately. Never drop unsupported sites. |
| Integer bound | 0, 1, limit-1, limit, limit+1, signed min/max where legal; account for overflow before algebraic rearrangement. |
| Loop | empty, singleton, 2 iterations, last iteration, nonuniform lengths, early break/continue, exceptional exit. |
| State/alias | two operations with same object, distinct objects, shared backing storage, mutation between sites, update vs insert. |
| Evaluation order | append event labels to a trace buffer; count evaluations, reads/writes, raises and short-circuits. Compare trace, not only return. Instrumentation must not itself change order/aliasing. |
| Callback | count, record arguments/order, return distinct values, test documented reentrancy/raise behavior where legal. |
| Numeric | signed zero, infinities, NaNs (payload/signaling only if contract exposes), ties, rounding modes, overflow/underflow, flags; use independent expected results and exact bitwise observations where contract requires. |
| Unicode | empty, one code unit, valid surrogate pair, isolated/high-high-low only if admitted, boundary indices. |
| Extraction/abstraction | each caller, early exits, distinct argument identities, mutable captures, callback/raise path and a near-miss that must remain separate. |

Use deterministic generator with recorded seed only after targeted witnesses. Never replace a known boundary witness with random sampling. Bound enumeration to available resources and record what was not enumerated. For performance use representative workloads after correctness checks, not the single minimal witness alone.

## 4. Execution checklist

- Work in authorized scratch/isolated worktree. Preserve original code and test source. Read `moon test --help`; run target-specific package tests or actual supported filter. Do not guess filter syntax. Run abort/crash probes separately to preserve suite execution and capture process exit/stdout/stderr.
- For each run record exact command, target, toolchain, revision, input, initial state, expected, observed, exit status. Save artifact bytes and digest if citing in ledger. A compilation failure is not a runtime witness. An unexecuted test is NOT_RUN.
- Compare return value, post-state, observable writes/order/count, error/abort/termination and resource behavior insofar as the contract requires. Do not infer side-effect equality from same categories. Tests of private helper functions do not replace public caller integration tests.
- On a mismatch: reproduce once under same configuration, minimize without changing domain, identify first divergence, then reject or narrow proposed rewrite. Preserve witness and controls. On pass: report tested domain, not universal correctness. If finite domain is exhaustively modeled, state model and proof boundary explicitly.

## 5. Probe record

```text
claim_id:
contract/source reference:
A / F / B:
required observable(s):
input and pre-state:
path/condition that discriminates:
expected and independent oracle:
actual A / F / B:
control cases and why:
command, target, toolchain, exit, artifacts:
minimality: removed dimensions; why remaining dimensions needed:
conclusion: refuted / supported on tested domain / unresolved:
```

Examples: in P10–P70, snippets/tables are conceptual probe designs. Their executed counterparts are the modules under [`examples/procedures`](../../examples/procedures/README.md), each with its command, target and recorded result; a design that has no module there was not executed. For your own task, convert the design into runnable target-specific tests using the repository's APIs, verify actual syntax and retain logs. Never report a design as a measurement or test result.

Gate transitions and the record each gate writes: [gates](../gates.md). Worked trace with its reject or defer branch: [P02 trace](../../examples/traces.md#p02).
