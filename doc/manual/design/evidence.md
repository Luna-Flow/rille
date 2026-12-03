# Evidence integration: design

## Separation

A structural finding is immutable. Evidence is a separate record with its own
identity, proposition, judgment, model, assumptions, method and whether it is
a necessary obligation of a rewrite. The candidate's `correctness` is
aggregated from its necessary obligations only:

- any refuted necessary obligation -> `refuted` (the rewrite is blocked);
- otherwise any unknown necessary obligation -> `unknown` (the rewrite is not
  proven);
- all necessary obligations proven -> `proven`;
- no necessary obligation -> `unknown`, never a proof.

`benefit` is separate from correctness. No numeric confidence is assigned.

## Repeated condition text

For `structural/repeated_condition_text`, the evidence reports:

| Proposition | Meaning |
| --- | --- |
| `same_condition_text` | normalized condition text is equal |
| `same_lexical_bindings` | the referenced `BindingId` sets are equal |
| `same_reaching_definition` | the reaching-definition ids are equal |
| `value_stability` | every referenced binding has one stable definition |
| `region_compatibility` | the conditions are in the same region kind |
| `same_runtime_value` | binding + reaching definition + stability |
| `predicate_equivalence` | finite Boolean equivalence under one model |
| `unsupported_semantics` | what could not be modeled, with its reason |

`same_runtime_value` and `predicate_equivalence` are necessary obligations.
A changed mutable value between occurrences refutes value stability and
therefore blocks the rewrite proposal. This is the intended result for the
RACB-002 "changed state" anti-rewrite example.

## Similar branch and loop shape

Shape findings get:

- `region_compatibility` — the same execution-region kind;
- `same_effect_categories` — equal possible-effect category sets;
- `behavior_equivalence` — always `unknown`, because equal shapes and equal
  effect categories do not imply equal behavior.

These findings are metrics, not rewrite proposals; they carry no necessary
correctness obligation.

## Profiles

`--profile structural` runs the same five rules over the same inventory and
accounting as v0.0.3 and computes no semantic facts. `--profile evidence`
additionally parses only the functions named by candidates and computes their
local models. Both profiles use the same repository inventory and structural
candidate accounting.
