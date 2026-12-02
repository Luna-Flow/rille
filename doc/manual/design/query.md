# query design

## Goal

Derived, read-only views of a decision graph: the index of a site's
occurrences, parents, subtrees, and the groups of call expansions whose
callee subtrees are the same. The graph is never changed; grouping is
presentation data, not a deduplication.

## Decisions

- `GraphIndex` owns a snapshot of the graph and its indices. `new` builds them
  once in `O(N)` space and expected `O(N)` time; a query costs `O(1)` plus
  its output. No iteration depends on map order: all iteration is in graph
  pre-order.
- Same expansions compare the complete pre-order sequence of
  `(site, resolution)` of a callee subtree (identity.md decision 1). A
  `SiteId` path already encodes the tree shape, so equal sequences mean equal
  structures. Grouping is exact bottom-up structural interning over an ADT
  signature (`site`, `Resolution?`, children ids): a cheap structural hash
  only chooses the candidate bucket, and the decisive comparison is
  structural equality, so a hash collision never joins two different
  subtrees. Resolution and `Unresolved` are compared structurally, never by
  a delimiter-based string. The graph root is a `Function`, never a call
  expansion. Groups are recorded in first-occurrence order, without a final
  sort.
- Subtrees are contiguous in pre-order, so `subtree` is a slice; `parent` is a
  single lookup; `occurrences` groups every node by its one site.
- `local_nodes` is a function's own nodes: the `Function` node and its
  subtree with every nested `Function` subtree (an expanded callee, recursive
  or not) skipped by `subtree_end`. The boundary is the `Function` node kind,
  never function-name equality, so a recursive expansion with the same key is
  still a callee, not the caller's own body.

## Boundaries

- No mutation of the graph or its JSON form; the grouping is not stored in
  the graph.
- Graph-local ids are not compared across graphs: a caller uses the owning
  graph, and external reports carry graph identity.
