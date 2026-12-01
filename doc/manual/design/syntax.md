# syntax design

## Design goal

rille reads MoonBit source with the official parser, which is young and
changes its tree between versions. One package holds that dependency and
gives the rest of rille values of its own.

## Constraints

- Only `syntax` imports `moonbitlang/parser` and `moonbitlang/lexer`; its
  public interface mentions no type of theirs.
- Positions become `@source.Span`: lines from the parser, columns in code
  points from its character counts (`cnum - bol + 1`).

## Design decisions

### Strict parse rate

A file counts as parsed only if the parser returns no report. On floating
(`library/src` and `tooling/src`) every file parses: 770 of 770 at main
11d18ce3 and 711 of 711 at f403bd66.

### A view, not a copy of the tree

The walker needs the tests, exits, calls and bindings of a body, each with
its text and position, and nothing else. The view keeps exactly those and
folds every other expression into `Steps` of its parts, in evaluation order,
so the walker has one case per kind of node and a parser upgrade that adds
expression forms changes only the lowering. Texts are cut from the source
by code-point offsets (the parser's unit) converted to `String` offsets.

### Types as written

A binder's type is kept only when the source writes it as a type name
(`x : Interval`, `self` of a method, a record field `lo_ : @binary.Binary`).
Type arguments, optional types and inferred types are not kept: rille
resolves by what is written and does not infer.

## Boundaries

No file is read here; the executable reads files and passes their text.
