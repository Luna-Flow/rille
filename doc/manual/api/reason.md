# `reason`: API

- `Model::new(id~, kind~, assumptions~, variable_names~, max_variables~,
  budget~)` — validated finite domain (maximum 12).
- `Model::compatible` — rejects different domains or assumptions.
- `Formula::{True, False, Atom, Not, And, Or}`, `Formula::atom`,
  `Formula::from_bool`, `Formula::atoms`.
- `satisfiable`, `implies`, `equivalent`, `contradiction`, `tautology`.
- `Decision::Proven(proof, witness) | Refuted(counterexample) | Unknown(reason)`.
- `Proof` — method, model, assumptions, domain size, assignments checked.
- `eval_reference` — independent evaluator used by the tests.

See [design](../design/reason.md).
