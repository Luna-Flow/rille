# P10 — Ad hoc branch / redundant condition elimination

**Entry:** a special case, repeated check, fallback, or guard appears unnecessary. **Goal:** eliminate one redundant evaluation or branch without changing the contracted behavior. **Do not start by deleting branches.**

## Checklist

1. Execute P00/P01 as applicable. Locate the complete dispatch, not just the suspicious arm. Record ordered predicates `p1 ... pn`, leaf operations (including arguments), and all early returns/raises. For an ordered if/else chain the actual domain of arm i is `!p1 && ... && !p(i-1) && pi`, not pi alone. Else is the residual domain. Do not model arbitrary match patterns as Boolean atoms.
2. Classify the suspected special case: duplicate evaluation, subsumed domain, duplicated leaf, impossible path, or necessary exceptional behavior. For each branch record contract reason, boundary input, state read/write, called functions, observable effect and exit. Keep error handling, NaN/zero, overflow, empty input, target-specific fallbacks and fast paths distinct until checked.
3. If repeated condition candidate exists, request `rille_run query obligations --db "$DB" --id "$C" --kind remove_repeated_condition --max-output-bytes 48000`. For hoisting use P20 and `hoist_condition`; for similar_branch_shape use `merge_branches`; for a proven dead site use P50. These commands are only supported on their admitted rule families. No matching candidate -> source-only investigation.
4. Write the precise before/after mapping. Ask: can the removed check run on a path not reaching the surviving one? Can anything change the referenced value between evaluations? Does the removed evaluation call, allocate, raise, abort, suspend or alter state? Does the replacement run more/fewer times or earlier? A global predicate proof settles none of those questions by itself.
5. **Decision:** a necessary difference -> stop this rewrite, preserve its witness. Unsupported condition -> source/contract proof or probe, not automatic rejection. Identical leaf names with different arguments -> compare argument semantics and order; neither harmless nor equivalent by default. An apparent fast path can be semantically redundant but profitable; use P70 before removing it on performance grounds.
6. Execute P02. Choose one input in each nonempty effective arm, the smallest boundary crossing between adjacent arms, and an input exercising intervening state mutation. Compare return, effects and evaluation count. If asserting redundancy universally, prove coverage of all admitted inputs or record precisely what remains unresolved.
7. Only after gates G3–G5, remove the smallest branch/check. Keep independent regression. Rescan; inspect whether the same problem disappeared or merely moved. A lower candidate count is not correctness.

## Minimum probes

| Suspect | Witness / control | Decision |
| --- | --- | --- |
| `if p { A }; if p { B }` | p=true/false; trace A then B; verify p evaluation effects; include mutation between checks if possible | merge into one `if` only if both evaluations really use same value and effects/order preserved |
| `if p { A }; if q { B }` where p allegedly implies q | p=true,q=false counterexample; then p=true,q=true and p=false controls; establish whether those valuations are allowed | do not eliminate q using implication if path/state differs |
| repeated capacity check before update | existing key at threshold vs absent key at same threshold; observe growth and post-state | hoisting before existing-key path changes permitted behavior if updates must not grow |
| branch returns same result but does extra work | same result with trace counter, exceptional or callback path | return equality alone insufficient |

Example: `if flag { count += 1 }; if flag { count += 2 }` over an immutable Bool can be consolidated; all two valuations yield 0 or 3. The superficially similar version with `flag` assigned between tests is a negative control. Construct a case with initial true and new false to distinguish them. These are proposed probes, not executed results.
