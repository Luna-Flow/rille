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

The analysis keeps four different propositions separate:

- `SameText`: normalized source text equality;
- `SameBinding`: the same lexical `BindingId`;
- `SameReachingDefinition`: the same reaching-definition ids;
- `SameRuntimeValue`: same binding, same reaching definition, stable value,
  with no invalidation.

`SameText` never implies any of the others.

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
