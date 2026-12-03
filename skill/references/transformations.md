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

## The plan command (v0.0.5 working tree)

`rille obligations --db <dir> --id <candidate> --kind <kind>` turns the table
into a checklist for one candidate of an evidence dataset. Three rewrites have
a static table, and the table depends on the kind, never on what the dataset
happens to hold:

| Kind | Rule | Obligations, in plan order |
| --- | --- | --- |
| `merge_repeated_condition` | `structural/repeated_condition_text` | `same_condition_text`, `same_lexical_bindings`, `same_reaching_definition`, `value_stability`, `same_runtime_value`, `predicate_equivalence` |
| `merge_similar_branches` | `structural/similar_branch_shape` | `region_compatibility`, `same_effect_kinds`, `behavior_equivalence` |
| `merge_similar_loops` | `structural/similar_loop_shape` | `region_compatibility`, `same_effect_kinds`, `behavior_equivalence` |

Read the plan as rille's own floor, not as this page's whole table: it names
only propositions the analyzer computes, so a rewrite that needs a fact outside
those lists — ownership, evaluation order, effect propagation — is not covered
by it, and this page still applies.

Each obligation is judged only by records that state the same proposition:

- `proven` — a proven record states it;
- `refuted` — any record refutes it, and a refutation outranks a proof;
- `unknown` — a record states it but establishes nothing;
- `missing` — no record states it. The dataset never asked, which is weaker
  than `unknown` and never a proof.

The plan's `status` is `blocked` if anything is refuted, `incomplete` if
anything is unknown or missing, and `obligations_met` only when every
obligation is proven. `obligations_met` is not a certificate: a plan describes
a rewrite that has not been performed, so `transformation_correctness` stays
`unknown` and `certifies_transformation` is `false`. A record the producer
marked `necessary` outside the table appears under `necessary_not_planned`; do
not drop it because the plan did not list it.

Two consequences worth stating in a report:

- A shape finding is a metric. Its plan always ends `incomplete`, because
  `behavior_equivalence` is the behaviour itself and no observation of shape or
  effect kinds establishes it. That is the machine-readable form of "a metric
  is not a rewrite proposal".
- A `--profile structural` dataset holds no records at all, so `obligations`
  refuses it instead of printing six `missing` rows that read like a verdict.

## What this milestone does not do

- It does not generate or certify patches.
- It does not turn analyzer evidence into transformation correctness, and an
  `obligations_met` plan certifies nothing until the edit exists and a named
  verifier checked it.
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
