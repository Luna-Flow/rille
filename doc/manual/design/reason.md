# Finite Boolean reasoning: design

## Domain

A model is an ordered finite domain of immutable Boolean parameters from one
semantic model and source snapshot. Names are unique; the default maximum is
12 variables and the implementation rejects a larger maximum. Every model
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
substitution is bounded at four aliases in a chain; a longer chain is reported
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

`predicate_equivalence` is decided as two implications under a premise rather
than as a bare equivalence: every condition may assume the branch decisions
that reach it, so the premise is the conjunction of both sites' paths. With no
recorded path the premise is `true`, which is plain equivalence; a decision on
the path is never weaker than the unqualified one, because an empty or
unavailable path falls back to `true`.

Every proof records the method, model, assumptions, domain size and number of
assignments checked. A proposition is proven only under those explicitly
recorded assumptions.

## Oracles

The decision evaluator is a bit-mask evaluator. An independent reference
evaluator uses an explicit variable-to-value map and a separate structural
traversal. Tests enumerate small domains and compare both evaluators on
every assignment, in addition to hand-written truth tables for implication,
equivalence, contradiction and counterexamples.
