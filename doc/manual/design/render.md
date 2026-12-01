# render design

## Design goal

The same graph serves three readers: a person in a terminal, a page of the
manual, and a hand-drawn table to compare with. `render` gives each one form
of the graph, all made from the graph alone, so they never disagree.

## Constraints

- Pure functions from `@graph.Graph` to `String`; no IO.
- Only the public interface of `graph` is used: what a renderer shows is in
  the JSON form too.
- Deterministic: nodes are named and listed in pre-order, so equal graphs
  print equal text.

## Design decisions

### One numbering of tests

Every renderer numbers the tests `T1`, `T2`, ... in pre-order, the order a
hand-drawn table lists them, so a line of `test_list`, a node of the tree
and a box of a diagram can be matched by their number.

### Short names in diagrams

Node ids are paths and long; the diagrams name nodes `n0`, `n1`, ... in
pre-order, and the label carries the kind, the text and the line.

### Texts on one line

Labels put source texts on one line and cut them at a width, by default
`default_width` (80 characters), with `...` (a private helper, `one_line`,
shared by the four renderers). The cut is a matter of presentation: a
renderer takes `cut=Width(n)` for another width and `cut=Full` for none
(`--width N`, `--no-truncate`). `Cut` is a closed type rather than an
optional width, so that a call says which of the two it means. The JSON form is the data and is never cut;
the conditions of `--format tests --no-truncate` are those of the JSON
form, with runs of white space made one space.

## Boundaries

No layout of its own: Mermaid and Graphviz lay the diagrams out.
