# source design

## Design goal

Every layer of rille talks about places in the source: the syntax layer
makes them, the graph stores them, the renderers print them. `source` gives
them one type that depends on nothing, so no layer has to import another
layer only for a position.

## Constraints

- No dependency, not even on the parser: the parser's positions are turned
  into `Span` in the syntax layer and nowhere else.
- Plain values: both types are `pub(all)`, since neither has an invariant
  that a constructor could check better than the parser that makes them.

## Design decisions

### Columns in code points

The MoonBit parser counts characters as Unicode code points. A `Span` keeps
that count, so a column matches what an editor shows for the line; the
syntax layer converts to `String` offsets when it cuts text.

## Boundaries

`source` does not read files; reading is done by the executable.
