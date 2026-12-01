# resolve design

## Design goal

Follow a call into the function it calls when, and only when, the source
says which function that is. A wrong expansion would put another function's
tests into a decision graph; an honest "unresolved" costs a reader one look.

## Constraints

- Syntax only: no type inference, no trait resolution.
- Failure is a value (`@graph.Unresolved`) with the reason, never a guess
  and never an abort.
- No hidden state: the only state is the cache of package indexes inside a
  `Resolver` value.

## Design decisions

### What counts as written

| Call | Resolved to |
| --- | --- |
| `f(...)` | the function `f` of the package, else a name brought in by `using @p { f }` |
| `@p.f(...)` | `f` in the package the alias `p` imports, when it belongs to the module |
| `T::m(...)`, `@p.T::m(...)` | the method `m` of the type as written: inherent methods first, then `impl ... for T with m` |
| `x.m(...)` | as `T::m`, when the type `T` of `x` is written: a parameter or `let` with a type, `self` of a method, or a record field whose declaration writes its type |

Everything else stays unresolved with its reason: a method on a value whose
type is not written (the package's methods of that name are listed as
candidates, none chosen), a type of `core` or of a package outside the
module, a trait method, a callee that is an expression, and a name with two
or more definitions for the target.

### Aliases belong to the package that writes them

A `WrittenType` carries the package it was written in. The field
`lo_ : @binary.Binary` of `interval`'s `Interval` resolves `@binary` through
`interval`'s imports even when the call that reaches the field is in another
package.

### Files of unknown target condition are marked

A file whose condition in `moon.pkg` rille does not understand is read for
every target. Its definitions carry `target = Unknown(file~)`, and the walk
puts that mark on every call resolved to one of them, and on an ambiguous
call one of whose definitions is in such a file, so a reader sees why the
resolution may be wrong.

## Boundaries

Generic types are resolved by their name only; `T?` and function types are
not followed.
