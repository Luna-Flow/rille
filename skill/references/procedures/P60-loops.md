# P60 — Loop fusion / redundant pass removal

**Entry:** similar_loop_shape, repeated traversal, or loop-invariant check. **Goal:** remove one pass only when iteration and observable behavior allow it.

1. Record iteration domain, length, indexing, order, initialization, update, exit conditions, data dependencies, aliases and exceptions for each loop. If invariants are suspected use P20. `similar_loop_shape` is not equality of domains.
2. For a matching candidate run `rille_run query obligations --db "$DB" --id "$C" --kind fuse_loops --max-output-bytes 48000`. Independently establish domain equivalence, dependency/alias freedom, control exits, exception behavior and observable order. A machine shape observation proves none of these.
3. Compare trace before `A0,A1,...,B0,B1,...` vs after `A0,B0,A1,B1,...`. Find dependencies from A later iteration to B earlier iteration, overlapping buffers, callbacks, short-circuit exits or raises. If effects do not commute or required order changes, reject fusion. If a reduction consumes the entire first pass, do not fuse without an independent valid reformulation.
4. Probe empty, one element, two elements (minimum for reordering), distinct and aliased buffers, unequal lengths if allowed, first/last failure, early exit and callback order. Example: A writes every element, B reads the next element. With two elements, fused B0 may read old A1; choose distinct values to expose it. Compare entire output and trace, not just sum.
5. Perform isolated patch, verify original caller contract and full regression, then benchmark representative sizes only if claiming speed/memory gain. An eliminated pass can increase allocation or inhibit optimization. Keep actual measured results separate from structural count.

Gate transitions and the record each gate writes: [gates](../gates.md). Worked trace with its reject or defer branch: [P60 trace](../../examples/traces.md#p60).
