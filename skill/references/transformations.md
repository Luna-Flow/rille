# Transformations: obligations before edits

A rewrite is safe only when every necessary obligation holds *and* the concrete
patch has been verified. The analyzer does neither by itself. `obligations`
lists the rows a rewrite kind needs and judges each one only from admissible
evidence; today only two rows can be discharged that way (below), so every
other row is resolved by the investigator with independent evidence
(procedures P10–P70, probes P02). No command certifies a transformation, so
`transformation_correctness` stays `unknown` in every report.

Which procedure uses which kind: P10 `remove_repeated_condition` and
`merge_branches`; P20 `hoist_condition` and `cache_value`; P30
`extract_function` (and `merge_branches`); P50 `remove_unreachable_branch`; P60
`fuse_loops`. P40 (abstraction design) and invariant proofs in P20 have no
rewrite kind: use the procedure's manual checklist, never an invented
`--kind`.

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
blocks that specific rewrite; an `unknown` or `missing` one leaves it unproven
until the investigator resolves it independently. An `incomplete` plan is not a
prohibition on an isolated experimental patch (gate G4); it is a prohibition
on claiming proof.

## The plan command (v0.0.5 working tree)

`rille obligations --db <dir> --id <candidate> --kind <kind> [--site <site>]`
turns the table above into a typed checklist for one candidate of an evidence
dataset. The seven kinds and their rows are fixed; the table depends on the
kind, never on what the dataset happens to hold:

| Kind | Rule(s) | Rows, in plan order |
| --- | --- | --- |
| `remove_repeated_condition` | `repeated_condition_text` | `predicate_equivalence`, `path_execution_preserved`, `value_stability_interval`, `evaluation_effects_preserved`, `evaluation_order_preserved` |
| `hoist_condition` | `repeated_condition_text` | `target_path_coverage`, `evaluation_frequency_preserved`, `evaluation_order_preserved`, `value_stability_interval`, `evaluation_effects_preserved`, `control_exits_preserved` |
| `merge_branches` | `similar_branch_shape` | `branch_path_relation`, `binding_argument_equivalence`, `observable_effects_preserved`, `evaluation_order_preserved`, `result_equivalence`, `control_exits_preserved` |
| `extract_function` | `similar_branch_shape`, `similar_loop_shape` | `free_captured_bindings_preserved`, `ownership_aliasing_preserved`, `control_exits_preserved`, `raise_effect_propagation_preserved`, `evaluation_order_preserved` |
| `fuse_loops` | `similar_loop_shape` | `iteration_domain_equivalence`, `dependency_alias_freedom`, `control_exits_preserved`, `exception_behavior_preserved`, `observable_order_preserved` |
| `cache_value` | `repeated_condition_text` | `referential_transparency`, `value_stability_interval`, `lifetime_ownership_preserved`, `evaluation_frequency_preserved`, `memory_cost_contract` |
| `remove_unreachable_branch` | `repeated_condition_text`, `deep_nesting` | `path_unsatisfiable`, `reachable_behavior_preserved`, `reachable_effects_preserved`, `domain_coverage` |

`merge_repeated_condition`, `merge_similar_branches` and
`merge_similar_loops` are deprecated aliases of `remove_repeated_condition`,
`merge_branches` and `fuse_loops`; the plan reports the canonical kind.
`decision_density` is a metric and has no rewrite kind.

Only two rows can be discharged by an analyzer record today, and only through
the validated evidence reader:

- `remove_repeated_condition.predicate_equivalence` by a global
  `predicate_equivalence` record of corrected model `semantic-local/4`, under
  the dataset's own program model and assumptions, whose typed subject covers
  exactly every site of the candidate (a proof) or names a site pair of it with
  a counterexample (a refutation);
- `remove_unreachable_branch.path_unsatisfiable` by a `path_unsatisfiable`
  record whose `exact_site` subject is the site named with `--site`. Without
  `--site` that row is `unknown` with `specific_site_required` and the plan
  lists the available sites.

No other proposition discharges a row. In particular `same_condition_text` is
equal text, not semantic identity; `same_lexical_bindings` and
`same_reaching_definition` are not runtime equality; `same_effect_kinds` is not
observable-effect equality; `same_region_kind` (equal region kinds) says
nothing about path coverage or execution frequency, and `region_compatibility`
is always `unknown`; `value_stability` is not
stability over an arbitrary interval. These appear under `observations`. A
refuted `same_reaching_definition` is reported as a `conservative_blocker` for
a reuse proposal, not as proof that every rewrite fails.

Row statuses:

- `proven` — an admissible record (exact subject, model, assumptions) proves it;
- `refuted` — an admissible record with a counterexample refutes it; a
  refutation outranks a proof, and the conflict is reported;
- `unknown` — the row applies but nothing admissible establishes it: an
  undecided record, records under different models, a record without a typed
  subject, or a row that needs a concrete proposal (`proposal_scope_missing`:
  an interval or a target location the generic plan does not have);
- `missing` — no record applies. The dataset never asked, which is weaker than
  `unknown` and never a proof.

The plan's `status` is `blocked` if a row is refuted, `incomplete` if a row is
unknown or missing, and `obligations_met` only when every row is proven.
`obligations_met` is not a certificate: a plan describes a rewrite that has not
been performed, so `transformation_correctness` stays `unknown` and
`certifies_transformation` is `false`. A record the producer marked `necessary`
outside the table appears under `necessary_not_planned`, and while it is not
proven the plan stays `incomplete`.

Two consequences worth stating in a report:

- A shape finding is a locator. Its plan always ends `incomplete`, because
  the producer's necessary `behavior_equivalence` record is not proven and no
  observation of shape or effect kinds establishes it. That is the
  machine-readable form of "a similar shape is not a rewrite proposal".
- A `--profile structural` dataset holds no records at all, so `obligations`
  refuses it instead of printing rows that read like a verdict.

## What this milestone does not do

- It does not generate or certify patches.
- It does not turn analyzer evidence into transformation correctness, and an
  `obligations_met` plan certifies nothing until the edit exists and a named
  verifier checked it.
- It does not accept a label or a display string as matching evidence: the
  proposition, sites, region and model must be the same.
- The obligations in the first table apply even when no command supports the
  rewrite: say what you checked, and keep `unknown` where you did not.

## Separating observation from claim

Write the report in four parts, never merged:

1. **Observation** — what the tool reported, with the exact fields.
2. **Proof boundary** — the model, assumptions and domain under which it holds.
3. **Proposed remedy** — the rewrite, as a concrete patch.
4. **Verified benefit** — only if a paired measurement exists.
