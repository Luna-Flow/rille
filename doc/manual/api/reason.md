# `reason`: API

- `Model::program(source_snapshot_id~, target~, declaration~, kind~,
  semantic_version~, assumptions~, binding_domain~, max_variables~,
  evaluation_budget~)` — a model of one declaration of a program;
  `Model::synthetic(namespace_name~, kind~, assumptions~, binding_domain~,
  max_variables~, evaluation_budget~)` — an abstract model that is never
  program evidence. Both validate the finite domain (at most
  `max_supported_variables`, 12).
- `Model::identity`, `identity_text`, `compatible` (rejects different domains
  or assumptions), `assumptions`, `domain`, `kind`, `max_variables`, `budget`.
- `ModelIdentity` — the canonical `model-identity/v1` text of a model;
  `ModelIdentity::parse` decodes it completely and returns `None` for any text
  that does not re-encode exactly.
- `Formula::{True, False, Atom, Not, And, Or}`, `Formula::atom`,
  `Formula::from_bool`, `Formula::atoms`.
- `satisfiable`, `implies`, `equivalent`, `contradiction`, `tautology`.
- `Decision::Proven(proof, witness) | Refuted(counterexample) | Unknown(reason)`.
- `Proof` — method, model, assumptions, domain size, assignments checked.
- `eval_reference` — independent evaluator used by the tests.

The generated interface `src/reason/pkg.generated.mbti` is the complete list.
See [design](../design/reason.md).
