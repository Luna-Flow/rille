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

## Package recipe

1. `inventory --format summary --package <P>` for the denominators.
2. `scan --package <P> --profile evidence --out <db> --format summary`.
3. `findings --group-by rule --db <db>` to size the families.
4. `findings --format compact --limit N --db <db>` to choose candidates, mixing
   rules rather than exhausting one.
5. `findings --format compact --with-evidence --limit M` for the shortlist, or
   `inspect --id A --id B --view evidence`.
6. Source at the reported span, then `inspect --view graph --max-nodes N`.

## Sampling, not a quota

- A small initial sample per rule is enough to learn whether the family is
  interesting. The 127-position workload in the field report is one observed
  package, not a universal count.
- Three candidates refuted by the same mechanism reduce the priority of that
  family. They never refute the rest of it.
- Record `deferred` with the reason and the count, and revisit sites that
  differ in package, file or shape.
- Do not add a blanket rule skip, and do not impose a total cap such as
  "investigate 10-20 candidates". Budget is external; saturation is a stated
  fact about the queue.
- If reading the source directly is cheaper than asking rille, read the source.
  The tool is not mandatory for a single obvious question.

## Cache what you already read

Use the ledger: `rille ledger annotate --id <candidate> --state examined
--note <what you checked>` after reading, and `--state deferred --note <why>`
when you skip. A restarted process then resumes from `ledger query --state
unexamined` instead of re-reading. `same file` is not `same site`: two
occurrences in one function are two sites with one file.
