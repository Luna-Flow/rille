# P20 — Invariant extraction, guard proof, hoisting and caching

**Entry:** repeated arithmetic bound, state predicate, loop guard or expensive expression. **Goal:** identify a property preserved over a specified interval/loop, then exploit it only if the concrete transformation preserves behavior.

## Checklist

1. Identify the program point and state variables. Write `I(s)` as a falsifiable predicate; record domain, arithmetic semantics (fixed width, overflow, signedness), representation contracts, and dependencies. Do not call a condition an invariant because it appears repeatedly.
2. Draw the transition table: entry initialization; each branch updating dependencies; every loop back edge; call/alias/callback; continue/break/return/raise; normal exit. A decision tree can locate relevant branches but does not compute induction or complete CFG edges.
3. Prove the obligations: initialization `Pre => I`; preservation `I && Guard && Transition => I'` for EACH reachable transition; use `I && Path => desired fact` at the proposed removal point; verify no overflow or invalid evaluation invalidates algebra. For an interval invariant prove it between exact sites. For a loop invariant include zero iterations and termination assumptions if relevant. If a transition is opaque, read its contract/implementation or defer; do not assert preservation from absence of visible mutation.
4. If eliminating a repeated condition, choose the corresponding P10 obligation kind. If moving a check, `hoist_condition`; if caching, `cache_value`, on repeated_condition_text only. These plans do not establish invariants or interval stability automatically. Arithmetic, general alias analysis and induction are outside the finite Bool analyzer. Use manual checklist for other cases.
5. For a hoist, list old/new execution domains, evaluation frequency, evaluation order, new lifetime and ownership; find paths that skipped the old expression (e.g. empty loop, failed guard). For caching, enumerate all writes to dependencies and aliases; compare retained allocation/lifetime and invalidation. For replacing a check with an assertion, verify the assertion's runtime semantics and build target.
6. Run P02 probes: smallest state violating initialization; smallest one-step transition violating preservation; one iteration vs two; boundary `n-1,n,n+1` if legal; overflow extrema; stale-cache sequence with a write between evaluations; zero iterations and early exit. A failed probe refutes the stated invariant, not every possible weaker invariant.
7. If property proven but rewrite obligations unresolved, record invariant as a useful finding without editing. Otherwise make one minimal change and independently verify. For measured benefit use P70.

## Worked derivation (illustrative, not a claim about a specific repository)

Assume `find` in a suffix of length m returns a valid match index i for a nonempty pattern of length k. Its contract gives `0 <= i` and `i + k <= m`. If `m <= n` holds by construction/preservation, then `i + k <= n`. A following check of that inequality can be redundant, provided addition is representable and the variables still name those lengths. Proof must cite the actual find contract and suffix update; a similarity finding is not evidence of it. Minimum probes: no match, exactly fitting match, last legal position, one-element pattern, empty pattern routed separately, repeated suffix update, overflow boundary only if constructible. A mutant changing suffix advancement must be detected by the regression.

## Output

Invariant expression, initialization proof, per-transition preservation table, exact use point, counterexample search, concrete rewrite obligations, remaining unknowns. Record source proof separately from runtime samples.

Gate transitions and the record each gate writes: [gates](../gates.md). Worked trace with its reject or defer branch: [P20 trace](../../examples/traces.md#p20).
