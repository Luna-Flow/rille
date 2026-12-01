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

Labels cut source texts to one line of at most 80 characters (a private
helper, `one_line`, shared by the four renderers); the JSON form keeps them
in full.

## Boundaries

No layout of its own: Mermaid and Graphviz lay the diagrams out.
