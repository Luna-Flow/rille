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
| `predicate_equivalence` | every exact site's condition is equivalent in one finite Boolean model, with no path assumed |
| `unsupported_semantics` | what could not be modeled, with its reason |

`same_runtime_value` and `predicate_equivalence` are necessary obligations.
Each proposition states exactly what it established:

- `same_reaching_definition` may be **refuted** when a binding reaches a
  different definition at the second occurrence;
- `value_stability` and `same_runtime_value` are only ever **proven** or
  **unknown**. A different reaching definition is not a concrete runtime value
  difference, so an unstable value yields `unknown` with the reason
  "no concrete runtime value difference was established". It still blocks the
  rewrite, because a necessary obligation is not proven, but the record never
  claims to have observed a difference.

This is the intended result for the "changed state" anti-rewrite
example: the candidate is `unknown`, not `proven`, and no step claims a value
it did not compute. `src/evidence/evidence_wbtest.mbt` and the negative fixture
`testdata/acceptance/negative` pin the behavior: two sites with equal rule,
summary and count but different sites are separate candidates; two identical
condition texts on one line with an assignment between them are not equal
values; a shadowed binding is not the same binding; and a candidate whose
obligations all hold still has no transformation correctness until a
transformation is attached.

## Similar branch and loop shape

Shape findings get:

- `region_compatibility` — the same execution-region kind;
- `same_effect_categories` — equal possible-effect category sets;
- `behavior_equivalence` — always `unknown`, because equal shapes and equal
  effect categories do not imply equal behavior.

These findings are metrics, not rewrite proposals; they carry no necessary
correctness obligation.

## Obligations and transformation correctness

A candidate carries two separate judgments:

- `obligation_status` (also `correctness`) — whether the evidence supports the
  claim that the repeated occurrence is the same problem;
- `transformation_correctness` — whether a specific rewrite is correct. It stays
  `unknown` ("no transformation was specified") unless a transformation is
  attached with `Dataset::set_transformation`, and a transformation alone is
  never enough: its correctness still requires every necessary obligation to be
  proven.

A dataset therefore never equates "the obligations hold" with "the rewrite is
correct", and `validate` on load rejects a candidate that claims transformation
correctness without naming a transformation.

## Profiles

`--profile structural` runs the same five rules over the same inventory and
accounting as v0.0.3 and computes no semantic facts. `--profile evidence`
additionally parses only the functions named by candidates and computes their
local models. Both profiles use the same repository inventory and structural
candidate accounting.
