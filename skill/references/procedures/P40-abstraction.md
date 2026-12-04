# P40 — Abstraction design / repeated protocol

**Entry:** repeated family of related operations, high decision density, or multiple extracted helpers with a genuine common semantic contract. **Goal:** reduce duplication of knowledge, not maximize genericity. Rille has no abstraction-design rule or rewrite kind; use it to locate source sites, then perform this procedure manually.

## Checklist

1. Select at least two independent real use sites and one near-miss that must remain distinct. If only one use exists, prefer local simplification; do not create an abstraction based on hypothetical future use. Record exact contracts, data domains, caller intent, effect/control semantics and extension axes. Use P01 to locate actual sites and P30 to understand differences.
2. Build a variation matrix: columns = concrete callers; rows = inputs, state, invariants, preconditions, outputs, errors, effects/order, target constraints, ownership and algorithm steps. Mark common semantic law, varying values, varying policy, incompatible behavior. A shared shape is not a shared law.
3. Choose the least powerful adequate mechanism in order: local simplification -> private concrete helper -> parameterized helper -> explicit type/state/data representation -> reusable trait/interface/module. Advance only if the previous level cannot express an actual requirement without duplication or contract loss. Do not invent a `rille obligations --kind abstraction_design` command.
4. Write candidate abstraction contract and a mapping from each caller's old contract to the common one. Specify law(s), e.g. identities, associativity, state-transition invariants, unit/range constraints, effect order and errors. Show how every old case is represented. Identify unsupported cases and how the API refuses them. Preserve existing public contract unless separately authorized; design a compatibility adapter if needed.
5. Challenge abstraction with the near-miss: if it accepts an invalid combination, forces callers to bypass invariants, needs a flag for every caller, or silently loses policy distinctions, narrow or reject it. Count genuinely removed duplicate knowledge separately from lines/branches. Check whether a new type/interface increases cognitive or runtime cost.
6. Build the smallest private implementation (P30). Probe two real callers, each exceptional path, near-miss rejection, combinations of independent policy parameters, and at least one law counterexample or deliberately invalid implementation. Exhaust small domains; otherwise test contract partitions, not arbitrary samples. Measure dispatch/allocation only if claiming improved performance.
7. Accept only if all caller contracts and required obligations hold, new invariants are documented/tested, and concrete use sites simplify. Keep public abstraction proposal separate from implementation if API decision is not authorized. Record alternative considered and reason rejected.

## Example variation matrix (illustrative)

Two numeric operations have same classification dispatch but different behavior for exceptional values. Common: classify operands and choose path. Different: rounding, flags, NaN propagation and signed-zero policy. Near-miss: operation with extra domain constraint. First extract classification if it is genuinely identical; do NOT abstract result computation by assuming all operations share exceptional semantics. Probe zero/negative zero, infinity, NaN and a normal pair under each operation's actual contract. If a single policy flag cannot express different exception order, retain separate logic.

## Deliverable

Variation matrix, shared law, non-goals, proposed API and alternatives, caller mapping, independent proof/test plan, near-miss and migration scope. 'Fewer lines' alone is insufficient rationale.

Gate transitions and the record each gate writes: [gates](../gates.md). Worked trace with its reject or defer branch: [P40 trace](../../examples/traces.md#p40).
