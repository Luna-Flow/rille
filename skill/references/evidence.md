# Evidence semantics

Evidence is attached to a structural candidate as **separate atomic records**.
Read one record at a time; never collapse several into a single vague claim.

## What a record names

| Field | Meaning |
| --- | --- |
| `proposition` | the single fact asserted, e.g. `same_condition_text` |
| `judgment` | `proven`, `refuted` or `unknown` — never a number |
| `model` | the program model and its identity the claim was made under |
| `assumptions` | the recorded assumptions of that model |
| `verification_method` | how the judgment was obtained |
| `necessary` | whether this fact is a necessary obligation of a rewrite |

## Propositions

| Proposition | What it may establish |
| --- | --- |
| `same_condition_text` | the two conditions normalize to identical text |
| `same_lexical_bindings` | the referenced bindings are the same |
| `same_reaching_definition` | the same reaching definition reaches both sites |
| `value_stability` | a referenced value is stable between the sites |
| `same_region_kind` | the two regions are the same kind of region |
| `region_compatibility` | always `unknown`: kind equality does not establish execution frequency or control dependence |
| `same_runtime_value` | never proven in this release; a different reaching definition is not a concrete runtime-value difference |
| `predicate_equivalence` | the finite Boolean predicates agree on **every** valuation of the model (global, exhaustively enumerated), over exactly the candidate's sites |
| `path_unsatisfiable` | the path premise of one exact site has no valuation in the finite model (a local fact about that site) |
| `path_implies_condition` / `path_implies_negation` | one site's path premise forces its condition true / false; `unknown` when the path is unreachable, never vacuously proven |
| `same_effect_kinds` | the two regions have the same effect kinds |
| `behavior_equivalence` | always `unknown`: equal shapes and equal effect kinds do not imply equal behavior |
| `unsupported_semantics` | always `unknown`: names what could not be modeled and why; recorded only when something was unsupported |

## Which candidates carry records

Only `structural/repeated_condition_text` (the propositions above except the
shape ones) and `structural/similar_branch_shape` /
`structural/similar_loop_shape` (`same_region_kind`, `region_compatibility`,
`same_effect_kinds`, `behavior_equivalence`) get evidence records.
`structural/deep_nesting` and `structural/decision_density` get none, so no
row of their plans is ever discharged by the analyzer.

## Raw judgment, admission, effective judgment

Every consumer (`obligations`, `findings --with-evidence`, `ledger`) reads a
record through one admission (`interpret_evidence`). The raw `judgment` is
never rewritten; what a consumer may act on is the *effective* judgment:

| Admission | When | Effective judgment |
| --- | --- | --- |
| `current_semantic_evidence` | a Boolean semantic record of model `semantic-local/4`, kind `immutable_bool_parameters`, exact assumptions, a typed subject of the scope its proposition needs, owned by the model's declaration, and a complete witness for a refutation | the raw one |
| `structural_observation` | any other proposition | the raw one, about that proposition only |
| `historical_observation` | a dataset or model of a withdrawn or unrecognized version (`semantic-local/2`, `/3`) | `unknown` |
| `undecided_evidence` | a current Boolean record whose raw judgment is `unknown` | `unknown` |
| `rejected_semantic_evidence` | no model or subject, an abstract or other model kind, wrong assumptions, a subject scope the proposition does not take (`incompatible_proposition_subject`), a foreign declaration, an invalid witness | `unknown` |

The subject each Boolean judgment is admitted over (any other subject is
`incompatible_proposition_subject`):

| Proposition | Judgment | Subject | Sites | Path premise |
| --- | --- | --- | --- | --- |
| `predicate_equivalence` | `proven` | `all_sites` | at least two | not required |
| `predicate_equivalence` | `refuted` | `site_pair` | exactly two | not required |
| `path_unsatisfiable` | `proven`, `refuted` | `exact_site` | exactly one | available |
| `path_implies_condition` | `proven`, `refuted` | `exact_site` | exactly one | available |
| `path_implies_negation` | `proven`, `refuted` | `exact_site` | exactly one | available |

So a `predicate_equivalence` proof over a pair, its refutation over all sites,
a path fact over several sites and a path fact without an available premise
are all rejected.

The model version, model kind and the model's bounds (alias substitution
depth, formula size, variable domain, evaluation budget) are stated once, in
the rille manual's semantic design page (`doc/manual/design/semantic.md`,
"Model version and limits").

## Interpretation rules

- `proven` means proven **under the recorded model and assumptions**, inside
  the supported finite domain — not a claim about the whole program.
- `refuted` names a counterexample or reason. A refuted *necessary* obligation
  blocks the candidate's rewrite.
- `unknown` states what was not established. The candidate stays a hypothesis.
- `predicate_equivalence` is the only proposition that can be `proven` as a
  semantic equivalence, and only when both sides project into the same finite
  immutable-Boolean domain and enumeration succeeded. It is **global**: the
  two conditions agree on every valuation, not only on the inputs that reach
  the sites, and it never borrows a branch decision from a path. An immutable
  local Bool alias is substituted by its definition, so an aliased condition is
  decided rather than reported as an unsupported name — and it can be
  **refuted** with a counterexample when two scopes bind the same alias text
  to different parameters.
- A proof's subject is the candidate's exact site set (`all_sites`); a
  refutation names the site pair and its counterexample. A record about other
  sites, or about some of them only, proves nothing about this candidate.
- The path propositions are **local** to one exact site and its own path
  premise. They are separate records, never part of `predicate_equivalence`,
  and two conditions that agree "on their paths" are not thereby equivalent:
  path categories do not establish equivalence.
- An unreachable path makes both implications `unknown` (`unreachable_path`),
  never vacuously `proven`. A satisfying valuation lives in the finite
  abstraction; it does not assert that the site executes on that valuation.
- `same_region_kind` says the two regions are the same kind of region; it does
  not mean they execute the same number of times or under the same control
  dependence. `same_effect_kinds` compares effect categories; equal categories
  do not establish equal behavior.
- An empty or incomplete obligation set is never a proof.

## Obligations and transformations

A candidate has two separate judgments:

- `obligation_status` — the judgment over the set of rewrite obligations. It is
  `unknown` (with a reason) until every necessary obligation is `proven`.
- `transformation_correctness` — the judgment of a *named* transformation. This
  release records no transformation, so it is always `unknown`; a
  `transformation_correctness: proven` without a named transformation is
  invalid and rejected by `rille validate`.

A `proven` obligation status does **not** establish transformation
correctness: correctness requires independently verifying a concrete, named
transformation. Neither a structural candidate nor a proven atomic proposition
implies a correct rewrite on its own.
