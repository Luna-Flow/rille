# Finite Boolean reasoning: design

## Domain

A model is an ordered finite domain of immutable Boolean parameters from one
semantic model and source snapshot. Names are unique; the default maximum is
`model_max_variables` (the [semantic model limits](semantic.md#model-version-and-limits))
and the implementation rejects a larger maximum. Every model
records its id, kind, assumptions and evaluation budget.

## Formulas

```text
formula ::= true | false | atom v | not formula
          | formula and formula | formula or formula
```

Only `Bool` literals and immutable `Bool` parameters from the same model are
atoms. A comparison, field access, call or any other expression outside the
subset is not approximated as an atom: the projection reports `unknown` with
the unsupported reason. Consequently a concrete program equivalence is never
claimed from opaque predicates.

An immutable local `Bool` binding is not an atom: its definition is
substituted, because a condition that names an alias and a condition that
spells the expression out can only be compared through the definition. The
substitution is bounded at `substitution_depth` aliases in a chain; a longer chain is reported
as unsupported instead of followed, and the bindings the definition names stay
part of the condition's value facts, so a stable alias cannot hide a parameter
whose value moves. A mutable local is never substituted: it can change between
the two uses.

## Decisions

- `satisfiable(model, f)`: `Proven(proof, witness)` when a witness is found;
  `Refuted` when the domain is exhausted; `Unknown` when the budget is
  exhausted or an atom is outside the domain.
- `implies(model, a, b)`: exhaustive search for `a && !b`. A counterexample
  is `Refuted`; no counterexample is `Proven` with the number of assignments
  checked.
- `equivalent`: both implications.
- `contradiction`: no satisfying assignment.
- `tautology`: no assignment satisfies the negation.

`predicate_equivalence` is a universal statement over the candidate's exact
sites: every site's condition is equivalent to every other's in one finite
Boolean model, with no path assumed. It is not qualified by the branch
decisions that reach the sites, because two sites' paths can be jointly
unsatisfiable, and under such a premise any pair would be vacuously equal. One
counterexample between two compatible sites refutes it; a site outside the
subset, incompatible models or a missing site leave it `unknown`. What a path
establishes is recorded separately for each site: `path_unsatisfiable`,
`path_implies_condition` and `path_implies_negation`, where an unsatisfiable
path makes both implications `unknown` rather than vacuously `proven`.

Every proof records the method, model, assumptions, domain size and number of
assignments checked. A proposition is proven only under those explicitly
recorded assumptions.

## Oracles

The decision evaluator is a bit-mask evaluator. An independent reference
evaluator uses an explicit variable-to-value map and a separate structural
traversal. Tests enumerate small domains and compare both evaluators on
every assignment, in addition to hand-written truth tables for implication,
equivalence, contradiction and counterexamples.
