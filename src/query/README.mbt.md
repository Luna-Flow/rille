# query

Read-only derived views of a decision graph: a `GraphIndex` that answers
occurrences by site, parents, subtrees, and the groups of expanded calls
whose callee subtrees are the same expansion. The graph itself is kept
whole and never changed; grouping is presentation data, not a deduplication.

```moonbit nocheck
let index = GraphIndex::new(graph)
let occurrences = index.occurrences(site)   // every node at the site, pre-order
let parent = index.parent(id)               // None for the root
let subtree = index.subtree(id)             // the node and its descendants
for group in index.same_expansions() {
  let first = group.representative()
  for member in group.members() { ... }
}
```

Two expanded calls are the same only when the complete pre-order sequence of
`(site, resolution)` of their callee subtrees is equal; a repeated expansion
that differs in one resolution (for example `depth_limit` instead of
`expanded`) is not the same.

See `doc/manual/api/query.md`, `tutorial/query.md` and `design/query.md`.
