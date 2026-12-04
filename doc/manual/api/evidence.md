# `evidence`: API

- `enrich(dataset, scan, repository)` — compute local evidence for the
  functions named by candidates and attach it to the dataset.
- Records for `repeated_condition_text`: `same_condition_text`,
  `same_lexical_bindings`, `same_reaching_definition`, `value_stability`,
  `same_region_kind`, `region_compatibility`, `same_runtime_value`,
  `predicate_equivalence`, the exact-site path facts `path_unsatisfiable`,
  `path_implies_condition` and `path_implies_negation`, and
  `unsupported_semantics` when something was not modeled.
- Records for `similar_branch_shape` and `similar_loop_shape`:
  `same_region_kind`, `region_compatibility`, `same_effect_kinds`,
  `behavior_equivalence`. `deep_nesting` and `decision_density` get none.
- Necessity is marked on each `EvidenceRecord`. `predicate_equivalence` and
  `behavior_equivalence` are the only necessary records. `region_compatibility`,
  `same_runtime_value` and `behavior_equivalence` are always `unknown`;
  `value_stability` is never `refuted`.
- Transformation correctness is separate: `Dataset::set_transformation` records
  a rewrite, and `transformation_correctness` stays `unknown` until a
  transformation exists and its necessary obligations are proven.

What each record means, and which consumer may act on it, is in
[design](../design/evidence.md) and in the shared admission of
[`dataset`](dataset.md).
