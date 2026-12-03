# Transformations: obligations before edits

A rewrite is safe only when every necessary obligation holds *and* the concrete
patch has been verified. In this milestone the analyzer computes the first part
for the evidence profile and nothing for the second: no command certifies a
transformation, so `transformation_correctness` stays `unknown` in every
report.

## Obligations to name before editing

State them explicitly, in this order, for the rewrite you plan:

| Rewrite | Necessary obligations |
| --- | --- |
| remove a repeated condition | predicate equivalence under the reaching state, path execution, value stability, evaluation effects and order |
| hoist a condition | target path coverage, evaluation frequency and order, value stability, effects, control exits |
| merge branches | path relation, equal bindings and arguments, observable effects and order, result and control transfers |
| extract a function | free and captured variables, ownership/aliasing, control transfer, raise and effect propagation, evaluation order |
| fuse loops | iteration domain, dependency and alias freedom, exits and exceptions, observable ordering |
| cache a value | referential transparency, value stability over the interval, lifetime and ownership, frequency and memory cost |
| remove an unreachable branch | the path conjunction is unsatisfiable, and the reachable behavior and effects are unchanged |

An empty obligation set is never a proof. A `refuted` necessary obligation
blocks the rewrite; any `unknown` one leaves it unproven.

## What this milestone does not do

- It does not generate or certify patches.
- It does not turn analyzer evidence into transformation correctness.
- It does not accept a label or a display string as matching evidence: the
  proposition, sites, region and model must be the same.
- `references/transformations.md` policy applies even when no command supports
  it: say what you checked, and keep `unknown` where you did not.

## Separating observation from claim

Write the report in four parts, never merged:

1. **Observation** — what the tool reported, with the exact fields.
2. **Proof boundary** — the model, assumptions and domain under which it holds.
3. **Proposed remedy** — the rewrite, as a concrete patch.
4. **Verified benefit** — only if a paired measurement exists.
