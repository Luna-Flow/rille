# graph tutorial

This page shows how to read a decision graph in a program: walk its tests in
order, follow edges, and print the JSON form.

| I want to | Use |
| --- | --- |
| list the tests in order | `Graph::tests` |
| follow a node's children | `Graph::children` |
| find a node by id | `Graph::node` |
| save the graph | `Graph::to_json` |
| save it with what produced it | `Graph::document` |
| build a graph by hand (tests, tools) | `GraphBuilder` |

## Quick start

```moonbit
test "tests in order" {
  let span : @source.Span = { file: "a.mbt", start_line: 1, start_col: 1, end_line: 1, end_col: 2 }
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m", package_path="m", entry="f", depth=0, target="native",
    root=@graph.FnKey::new("m", "f"), span~,
  )
  let a = b.add(root, Body, If(cond="a"), span)
  ignore(b.add(a, Else, Guard(cond="b"), span))
  let graph = b.finish()
  inspect(graph.tests().map(n => n.kind.name()).join(" "), content="if guard")
}
```

## Everyday tasks

### Print each test with its position

```moonbit nocheck
for node in graph.tests() {
  println("\{node.kind.name()} \{node.span.start_text()}")
}
```

### Follow the calls that were expanded

```moonbit nocheck
for node in graph.nodes() {
  if node.kind is Call(callee~, resolution=Expanded(key)) {
    println("\{callee} -> \{key}")
  }
}
```

### Save the graph

`graph.to_json().stringify(indent=2)` gives the document of schema
`rille.graph/1`; equal graphs give equal text. `graph.document(producer)`
adds the `producer` object that `rille graph` prints, so the file says which
rille and which commit of the module it came from.

## Common pitfalls

- A node id names a node only in its own graph; use `site` to match the
  same place of the source across graphs or entries, or across two calls
  of the same callee within one graph.
- The guard of an arm is not on the `Arm` node: it is its child of kind
  `ArmGuard` under the `guard` edge, and it is a test.
- `GraphBuilder::add` raises `ClosedParent` when a node is added to a parent
  whose subtree was left: build depth first.

## Next steps

The [API](../api/graph.md) lists every field; the
[design](../design/graph.md) states the invariants and how ids are made.
