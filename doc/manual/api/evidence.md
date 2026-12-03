# `evidence`: API

- `enrich(dataset, scan, repository)` — compute local evidence for the
  functions named by candidates and attach it to the dataset.
- Evidence propositions for `repeated_condition_text`: `same_condition_text`,
  `same_lexical_bindings`, `same_reaching_definition`, `value_stability`,
  `region_compatibility`, `same_runtime_value`, `predicate_equivalence`,
  `unsupported_semantics`.
- Shape propositions: `region_compatibility`, `same_effect_categories`,
  `behavior_equivalence`.
- Necessary obligations are marked on each `EvidenceRecord`; the aggregate
  correctness is `refuted` if any necessary obligation is refuted, `unknown`
  if any is unknown, and `proven` only if all are proven. `value_stability` and
  `same_runtime_value` never yield `refuted`; an unstable value is `unknown`.
- Transformation correctness is separate: `Dataset::set_transformation` records
  a rewrite, and `transformation_correctness` stays `unknown` until a
  transformation exists and its necessary obligations are proven.

See [design](../design/evidence.md).
