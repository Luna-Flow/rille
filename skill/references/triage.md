# Triage: choosing what to investigate

The five structural rules name shapes, not defects. Each one asks a question
that the source must answer; none of them answers it.

| Rule | Ask | Cheap next step | Never infer |
| --- | --- | --- | --- |
| `similar_branch_shape` | Are the leaf operations, arguments, bindings and effects really repeated? | compare the source leaves and parameters of both branches | different arguments imply harmless |
| `repeated_condition_text` | Is it the same value, the same path coverage, the same effect and timing? | inspect both spans and their atomic evidence | equal text or a shared tail implies removable |
| `deep_nesting` | Which early exits exist, which guards imply which, which alternatives stay live? | classify the guards and the state changes between them | all guard chains are harmless |
| `decision_density` | Is one discriminant tested repeatedly, are the cases exhaustive, are the bounds necessary? | compare the branch predicates and the input domain | a state-machine rewrite is correct |
| `similar_loop_shape` | Do the iteration domains, dependencies, exits and ordering agree? | compare the loop headers and the body effects | the same shape implies safe fusion |

## Which procedure

| Rule | Procedures | Rewrite kinds it admits | Evidence records |
| --- | --- | --- | --- |
| `structural/repeated_condition_text` | P10, P20, P50 | `remove_repeated_condition`, `hoist_condition`, `cache_value`, `remove_unreachable_branch` | text, bindings, reaching definitions, stability, region, path facts, `predicate_equivalence` |
| `structural/similar_branch_shape` | P30, P40, P10 | `merge_branches`, `extract_function` | region kind, effect kinds, `behavior_equivalence` (unknown) |
| `structural/similar_loop_shape` | P60, P30, P20 | `extract_function`, `fuse_loops` | as for branch shape |
| `structural/deep_nesting` | P50 | `remove_unreachable_branch` | none |
| `structural/decision_density` | P40, P50 | none (a metric) | none |

Pass the rule ID to `--rule` exactly as `findings` prints it, with its
`structural/` prefix.

## Package recipe

Every command takes the same `--db "$DB"`; the ledger ones also take
`--ledger "$L"`. P01 §A is the full sequence with budgets.

1. `rille_run readonly inventory --module "$ROOT" --target "$T" --package "$P" --format summary`
   for the denominators.
2. `rille_run artifact scan --module "$ROOT" --target "$T" --package "$P" --profile evidence
   --findings selected --out "$DB" --format summary`.
3. `rille_run query findings --db "$DB" --group-by rule --max-output-bytes 12000` to size
   the families.
4. `rille_run query findings --db "$DB" --format compact --limit 10 --max-output-bytes 12000`
   to choose candidates, mixing rules rather than exhausting one.
5. `rille_run query findings --db "$DB" --format compact --with-evidence --limit 10
   --max-output-bytes 12000` for the shortlist, or `rille_run query inspect --db "$DB"
   --id "$A" --id "$B" --view evidence --max-output-bytes 48000`.
6. Source at the reported span, then `rille_run query inspect --db "$DB" --id "$C" --view
   graph --max-nodes 40 --max-output-bytes 16000` only if the local control
   structure is needed.

## Sampling, not a quota

- A small initial sample per rule is enough to learn whether the family is
  interesting. The 127-position workload in the field report is one observed
  package, not a universal count.
- Refuting several candidates by one mechanism lowers the priority of that
  family. It never refutes the rest of it: a sibling with different
  arguments, bindings or effects is a different question.
- Record `deferred` with the reason and the missing evidence, and revisit
  sites that differ in package, file or shape.
- Do not add a blanket rule skip, and do not impose a total cap such as
  "investigate 10-20 candidates". Budget is external; saturation is a stated
  fact about the queue (P01 §C).
- If reading the source directly is cheaper than asking rille, read the source.
  The tool is not mandatory for a single obvious question.

## Cache what you already read

Use the ledger: `rille_run ledger ledger annotate --db "$DB" --ledger "$L" --id "$C"
--state examined --note '<what you checked>'` after a real investigation, and
`--state deferred --note '<the missing evidence>'` when you stop. A restarted
process resumes from `rille_run ledger ledger query --db "$DB" --ledger "$L" --state
unexamined --limit 10 --max-output-bytes 12000` instead of re-reading. `same file` is not `same site`: two
occurrences in one function are two sites with one file.
