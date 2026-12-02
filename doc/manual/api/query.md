# query API

## Purpose

`query` holds read-only derived views of a decision graph: a `GraphIndex` that
answers occurrences by site, parents, subtrees, and the groups of expanded
calls whose callee subtrees are the same expansion. It depends only on
`graph` (and core). The graph is kept whole and never changed.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/query",
}
```

## Types and methods

```mbti
pub struct GraphIndex
pub struct ExpansionGroup
pub fn GraphIndex::new(@graph.Graph) -> Self
pub fn GraphIndex::graph(Self) -> @graph.Graph
pub fn GraphIndex::occurrences(Self, @graph.SiteId) -> Iter[@graph.Node]
pub fn GraphIndex::parent(Self, @graph.NodeId) -> @graph.Node?
pub fn GraphIndex::subtree(Self, @graph.NodeId) -> Iter[@graph.Node]
pub fn GraphIndex::same_expansions(Self) -> Iter[ExpansionGroup]
pub fn ExpansionGroup::representative(Self) -> @graph.NodeId
pub fn ExpansionGroup::members(Self) -> Iter[@graph.NodeId]
```

`new` builds every index once in `O(N)` space and expected `O(N)` time; a
query costs `O(1)` plus its output. All iteration is in graph pre-order.

- `subtree` includes the requested node and is empty for an absent id;
  `parent` returns `None` for the root or an absent id.
- `occurrences` returns every node at a site, not only test nodes; every node
  belongs to exactly one site.
- `same_expansions` yields only groups of two or more expanded calls whose
  callee subtrees are the same: the complete pre-order sequence of
  `(site, resolution)` is equal. A repeat that differs in one resolution is
  not the same. Grouping is by exact bottom-up interning, so no collision can
  join two different subtrees; the representative is the first member in
  pre-order.

See [the design](../design/query.md).
