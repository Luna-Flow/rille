# Semantic projection and local analysis: design

## Parser boundary

Only `syntax` imports `moonbitlang/parser`. It exposes two views:

- the structural view used by the decision graph (`Expr`, `FunctionDef`, ...);
- the semantic view (`SemExpr`, `SemFunction`, `SemBody`), which retains
  literals, variable references, `let`/`let mut` bindings, assignment and its
  left-hand side, sequential composition, `if`/`else`, supported guards,
  `return`, short-circuit `&&`/`||`/`!`, loops, and unsupported constructs
  with their spans.

An unsupported construct is `Unsupported(kind, text, parts, span)` or an
`Opaque(kind, text, parts, span)`. It is never lowered to an empty step; its
parts remain available for evaluation order and effects.

## Lexical bindings

`BindingId` is `(function ordinal in file, binder ordinal)`. Names are display
data. Lowering resolves references through a lexical environment, so
shadowing produces distinct ids and an assignment is tied to the binding it
writes.

## Reaching definitions

The analysis is acyclic and local:

- an initial definition for a parameter or `let`;
- a new definition for an assignment;
- a branch join unions the possible definitions of every binding;
- a loop body is analyzed once and joined with its entry state; the model
  records `loop_conservative = true`;
- an unknown call invalidates every mutable binding (it may write through an
  alias);
- an unsupported construct or a write with no lexical binding invalidates
  mutable facts and records a diagnostic.

This is not full MoonBit type inference and not general SSA. It establishes
only local facts such as "this name still refers to the same binding and the
same reaching definition".

## Value propositions

The analysis keeps these propositions separate, and none implies the next:

- `SameText`: normalized source text equality;
- `SameBinding`: the same lexical `BindingId`;
- `SameReachingDefinition`: the same reaching-definition ids;
- stability: every referenced binding has exactly one reaching definition that
  has not been invalidated.

They are facts about references, not values. There is no runtime-value
theorem: `same_runtime_value` is always `unknown` in this release, even when
the binding, the reaching definition and stability all agree.

## Boolean conditions

A condition is projected into a finite Boolean formula over the function's
immutable `Bool` parameters and admitted local aliases, or it is unsupported
with a reason. The projection is local and conservative:

- **State.** For each binding the analysis keeps the set of reaching
  definitions, the bindings invalidated with their reason, the admitted Boolean
  aliases and the path premise at this point.
- **Aliases.** An unannotated, single, simple, immutable `let` outside a loop
  whose initializer itself projects is admitted as an alias. It is valid only
  while its own definition and every dependency still reach with the same
  single definition; lexical scope decides which binding a name refers to.
  Substitution nests at most 4 definitions deep (`substitution_depth`).
- **Joins.** At a branch join the reaching definitions are unioned, and an
  alias survives only when both sides hold the same alias and it still
  reaches. A loop body is analyzed once and joined with its entry state.
- **Invalidation.** An unknown call, an unsupported construct or a write with
  no lexical binding discards the aliases and the path premise (and
  invalidates mutable bindings), rather than assuming purity.
- **Bounds.** A formula has at most 256 nodes (`formula_node_limit`, counting
  expanded alias nodes); a larger one makes the condition unsupported. A
  function with more than 12 `Bool` parameters (`model_max_variables`) gets no
  finite model, so none of its conditions is decided. Neither bound is
  approximated.

Two different formulas come out of this:

- the **global condition formula** of each site, which `predicate_equivalence`
  compares over every valuation of one model, with no path assumed;
- the **path premise** of each exact site (`None` when unavailable, never
  `True`), from which the local `path_unsatisfiable`,
  `path_implies_condition` and `path_implies_negation` records are decided.
  An unsatisfiable path makes both implications `unknown`.

## Regions

Regions are classified independently of whether their semantics are
analyzable: function entry, conditional evaluation, then/else branches, loop
initialization, iterable evaluation, loop condition, loop body, loop update,
normal loop exit, call receiver, call arguments, closure bodies and handlers.

## Effects

Effects reuse `flow.Effect`, a finite powerset over eight categories. Join is
set union, `empty` is the unit and `unknown` is absorbing. A call is unknown;
purity is never inferred from the absence of visible calls. A loop adds
`diverge` because it may not terminate. An unsupported construct or closure
is unknown with an explicit reason. Equal effect-category sets say nothing
about order, commutativity or behavior.
