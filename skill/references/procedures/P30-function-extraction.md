# P30 — Function extraction / duplicated body consolidation

**Entry:** two or more similar leaf/body shapes, repeated protocol fragment, or duplicated loop body. **Goal:** extract the smallest private helper whose callers preserve their contracts. Similarity is a locator, not an extraction proof.

## Checklist

1. Read all selected source bodies and their surrounding control context. Mark entry/exit, parameters, free variables, mutable captures, local definitions, borrowed/shared objects, errors and effects. Do not extract noncontiguous fragments merely because their graph shapes match.
2. Align bodies line-by-line into a table: common operations, varying values, varying operators, different order, different exits, different pre/postconditions. Distinguish a value parameter from a delayed computation/callback. Preserve argument evaluation timing and multiplicity. Mark each difference as essential or independently proven irrelevant.
3. For a similar_branch_shape or similar_loop_shape candidate run `rille_run query obligations --db "$DB" --id "$C" --kind extract_function --max-output-bytes 48000`. For branch merging additionally use `merge_branches` only on similar_branch_shape. Independently check free/captured bindings, ownership/aliasing, control exits, raise/effect propagation and evaluation order. All are manual in this release. If no compatible candidate, use same manual obligations.
4. Define helper contract before code: input types and valid domain, returned value, post-state, errors/control transfer, observable order, ownership. Prefer explicit parameters and a concrete return; do not introduce a generic callback merely to avoid one duplicated line. If caller-specific `return`, `break`, `continue` or `raise` would change scope, preserve control at caller (e.g. explicit result) or reject extraction. Verify actual language syntax and effect annotations.
5. Probe every caller with distinct argument values, swapped values, shared object vs independent objects, early exit and error path, mutation between argument evaluations, and callback invocation counts where applicable. Use a trace to detect order differences; never compare only final return. Check helper in isolation AND through original callers. Try a near-miss fragment that must NOT be consolidated.
6. Extract one private helper and keep call sites otherwise unchanged. Run compile and targeted tests first, then original caller/package regression. If behavior preserved only for a subset, do not silently narrow the public contract. If generic/API design is desired, go to P40 after this gate.

## Minimum probe examples

- Two branches call `store(k,v)` but one computes v after `advance()`. Moving both computations into eager arguments may change order. Set `advance` to change a tracked counter, record both store arguments and trace; choose v dependent on counter. A control with pure arguments should not detect a difference.
- Two loop bodies differ in early return vs continue: length 2, first element triggers exit, second would emit an observable event. The test must detect if the extracted helper returns locally but caller continues.

## Hard stops

Unresolved capture, alias/lifetime, exceptional behavior, return target, target-specific API or overload -> no accepted extraction. An additional parameter is not automatically harmless. Never make a public abstraction the first step.

Gate transitions and the record each gate writes: [gates](../gates.md). Worked trace with its reject or defer branch: [P30 trace](../../examples/traces.md#p30).
