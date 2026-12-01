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

## Boundaries

No file is read here; the executable reads files and passes their text.
