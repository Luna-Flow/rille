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

For `structural/repeated_condition_text`, the evidence reports one record per
proposition. Every record but the path facts is about all of the candidate's
distinct exact sites:

| Proposition | What the record establishes | Necessary |
| --- | --- | --- |
| `same_condition_text` | the normalized condition texts are equal (structural) | no |
| `same_lexical_bindings` | the referenced `BindingId` sets are equal, or refuted when they differ (shadowing, different locals) | no |
| `same_reaching_definition` | the reaching-definition ids are equal, or refuted when a binding reaches a different definition | no |
| `value_stability` | every referenced binding has one stable reaching definition; otherwise `unknown`, never `refuted` | no |
| `same_region_kind` | the occurrences are in regions of the same kind | no |
| `region_compatibility` | always `unknown`: kind equality does not establish execution frequency or control dependence | no |
| `same_runtime_value` | always `unknown`: no runtime value is computed in this release, whatever the binding and reaching-definition comparison found | no |
| `predicate_equivalence` | every exact site's condition is equivalent in one finite Boolean model, with no path assumed: a proof over all sites, or a refutation naming the differing site pair and a counterexample | yes |
| `path_unsatisfiable`, `path_implies_condition`, `path_implies_negation` | a local fact about one exact site and its own path premise; an unreachable path makes both implications `unknown`, never vacuously proven | no |
| `unsupported_semantics` | always `unknown`: what could not be modeled, with its reason (recorded only when something was unsupported) | no |

Only `predicate_equivalence` is marked necessary. The path facts are separate
exact-site records; none of them is part of the global proof, and two
conditions that agree on their paths are not thereby equivalent.

The binding, reaching-definition and stability records are observations about
references, not values:

- `same_reaching_definition` may be **refuted** when a binding reaches a
  different definition at another occurrence. That is not a concrete runtime
  value difference.
- `value_stability` is only ever **proven** or **unknown**: it is `unknown`
  when a referenced value is assigned, loop-joined or invalidated by an unknown
  call, when a condition has no supported Boolean binding, or when an
  expression is outside the supported subset.
- `same_runtime_value` is never proven or refuted; its reason says which
  comparison it stopped at.

This is the intended result for the "changed state" anti-rewrite example: the
reaching definition differs, the runtime value stays `unknown`, and no record
claims a value it did not compute. `src/evidence/evidence_wbtest.mbt` and the
negative fixture `testdata/acceptance/negative` pin the behavior: two sites
with equal rule, summary and count but different sites are separate
candidates; two identical condition texts on one line with an assignment
between them are not equal values; a shadowed binding is not the same
binding; and a candidate whose obligations all hold still has no
transformation correctness until a transformation is attached.

## Similar branch and loop shape

Shape findings get:

- `same_region_kind` — the regions are of the same kind;
- `region_compatibility` — always `unknown`, as above;
- `same_effect_kinds` — the actual then/else regions (branches) or loop bodies
  (loops) have equal effect-kind sets; refuted when they differ, `unknown`
  when the regions or their effects are unavailable;
- `behavior_equivalence` — always `unknown`, because equal shapes and equal
  effect kinds do not imply equal behavior.

`behavior_equivalence` is marked necessary. Since it is never proven, a shape
finding can never have its obligations met: it is a metric that locates code to
read, not evidence that a rewrite is correct. `deep_nesting` and
`decision_density` candidates carry no evidence records.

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
