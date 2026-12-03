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
| `predicate_equivalence` | the finite Boolean predicates agree on the path that reaches the sites (exhaustively enumerated) |
| `same_effect_kinds` | the two regions have the same effect kinds |
| `behavior_equivalence` | always `unknown`: equal shapes and equal effect kinds do not imply equal behavior |

## Interpretation rules

- `proven` means proven **under the recorded model and assumptions**, inside
  the supported finite domain — not a claim about the whole program.
- `refuted` names a counterexample or reason. A refuted *necessary* obligation
  blocks the candidate's rewrite.
- `unknown` states what was not established. The candidate stays a hypothesis.
- `predicate_equivalence` is the only proposition that can be `proven` as a
  semantic equivalence, and only when both sides project into the same finite
  immutable-Boolean domain and enumeration succeeded. An immutable local Bool
  alias is substituted by its definition, so an aliased condition is decided
  rather than reported as an unsupported name — and it can be **refuted** with a
  counterexample when two scopes bind the same alias text to different
  parameters.
- `predicate_equivalence` is decided on the paths that reach the two sites: each
  condition may assume the branch decisions above it, and the verification text
  says "under the recorded path facts" when a path was used. An empty or
  unavailable path falls back to the whole model, so a path decision is never
  weaker than an unqualified one, but it is also not a claim about inputs the
  site can never see.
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
