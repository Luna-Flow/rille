# graph design

## Design goal

Route reviews of floating start from a decision graph of each operation: the
tests a call makes, in order, with their conditions and lines. `graph` is
the model of such a graph. Later versions attach measurements to its nodes
(coverage in v0.1, instruction counts in v0.2, rewrites in v0.3), so the
model names every node in a way that stays the same while the source does.

## Constraints

- No IO and no parser types: the model is built by the walker and read by
  the renderers, and a parser upgrade must not touch it.
- Types carry the meaning: closed enums for node and edge kinds, a payload
  per kind, distinct types for the three kinds of name.
- Invalid graphs cannot be built: the structs are read-only outside the
  package and only `GraphBuilder` makes nodes.

## Design decisions

### A tree in pre-order

A graph is a tree: a call that is followed gets its own copy of the callee's
body under it. Nodes are stored in pre-order, the order in which the flow
meets them, so the list of tests of a graph is the list a hand-drawn table
gives, top to bottom. Edges keep their source order.

### Invariants by construction

`GraphBuilder` keeps:

1. the first node is the root, a `Function` node;
2. ids are unique: a child's id is its parent's id followed by the edge that
   leads to it, counted per parent and edge kind (`then0`, `body2`);
3. every edge leads to a node of the graph, and every node but the root has
   one incoming edge;
4. pre-order: a child can be added only to a node on the open path, so the
   subtree of every node is contiguous.

The index from id to position is built as nodes are added, so `Graph::node`
is a map lookup.

### Three names for three things

| Name | Made from | Same when |
| --- | --- | --- |
| `FnKey` | package path and `name` or `Type::name` | the function keeps its name |
| `SiteId` | the function's key and the path of edges from its body | the shape of the function up to the node does not change |
| `NodeId` | the path of edges from the root | the shape of the graph up to the node does not change |

None of them uses a line number or a counter over the whole graph. An edit
above a function moves its lines but no id; an edit inside a function
changes the ids of the nodes after the edit in that function only. A callee
expanded at two calls has two node ids and one site: the site is what
coverage and costs attach to.

### Kinds carry their text

Each kind has the fields it needs and no other: an `Arm` has a pattern, its
guard is an `ArmGuard` test of its own with the guard's text, a `Call` has a callee and a `Resolution`, and an unresolved
call carries its reason as an `Unresolved` value. No node has an empty field
that belongs to another kind.

## Boundaries

- The model has no types of MoonBit values: it records what is written.
- Renderers other than JSON live in their own layer.
