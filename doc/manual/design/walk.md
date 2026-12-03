# walk design

## Design goal

Turn a function body into the list of tests a hand-drawn route review
gives, in the same order, with every call and exit in between.

## Constraints

- A pure fold: the same view and workspace give the same graph, byte for
  byte; the walk keeps no state outside the builder it fills.
- No abort: a builder error is raised as `DrawError::Build`.

## Design decisions

### What becomes a node

| Source | Node | Children |
| --- | --- | --- |
| `if c { t } else { e }` | `If(cond=c)` | `cond`, `then`, `else` |
| `guard c else { e }` | `Guard(cond=c)` | `cond`, `else`; the rest of the block follows as siblings |
| `match x { p if g => b }` | `Match(scrutinee=x)`; one `Arm(pattern=p)` per case, and under an arm with a guard an `ArmGuard(cond=g)` | `cond`, `arm`; an arm has `guard` (its `ArmGuard`, whose `cond` holds the steps of `g`) and `body` |
| `while c { b }` | `While(cond=c)` | `cond`, `body`, `else` |
| `for i = 0; c; i = i + 1 { b }` | `For(cond=c)` | `cond`, `body`, `else` |
| `for x in xs { b }` | `ForIn(binders=x, iterable=xs)` | `cond`, `body`, `else` |
| `try b catch { p => h }` | `Try`; one `Arm` per handler, with its `ArmGuard` as for `match` | `body`, `arm`, `else` |
| `return v`, `raise v` | `Return`, `Raise` | `return` |
| `abort(m)`, `panic()`, `fail(m)` | `Abort`, `Panic`, `Raise`, when the package defines no function of that name | `return` |
| a call | `Call(callee, resolution, target)` | `call`, to the callee's `Function` node when expanded |
| a closure, a local `fn` | `Closure`; its body is not walked | none |

`&&` and `||` inside a condition are part of the test's text; operators are
not calls.

### Order

Nodes are added in the order the flow meets them: in `f(a, b)` the steps
inside `a` and `b` come before the call, in `x.m(a)` the steps inside `x`,
then `a`, then the call. The steps inside a condition hang under the test's
`cond` edge, so the test precedes them in pre-order, as in a hand-drawn
table.

### Expansion

A resolved call is expanded when the callee is not already on the path from
the root (otherwise `BackEdge`) and the depth allows (otherwise
`DepthLimit`). An `extern` callee is `Unresolved(ExternStub)`. The path is
compared by exact definition identity, not by the printed key: a trait impl
that calls an inherent method printing the same `T::name` expands it, and
only a call back to the same definition is a `BackEdge`. The graph still
names the callee by its key.

### One decision per predicate

The walk makes each decision once on a path, the property rille's graphs
are read for. rille's own graphs show it: drawn with `--depth 0`, none of
the 103 functions of the core packages tests the same condition text twice
(the only repeated texts are four `for .. in` loops that pass over the same
collection twice),
and a reading of the graphs of `Walker::walk_call`, `Walker::call` and
`Resolver::type_home` finds no value tested twice under different texts
(each was restructured to that end: the callee is matched once and an exit
is decided only for a name with no definition; a call's body is matched
once and handed to `walk_body`; a type's alias is matched once).

### Tested by mutation

Eight mutations of the walk were each killed by a test: dropping arm
guards, skipping `else` branches, dropping the continuation after `guard`,
ignoring the path (no back edges), the depth limit off by one, walking
arguments after the call, dropping the unknown-target mark, and taking
`abort`, `panic` or `fail` for an exit when the package defines it.

## Boundaries

The walk reads syntax only; what `resolve` cannot resolve stays a call node
with its reason.
