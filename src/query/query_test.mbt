// Index tests on hand-built graphs. Expected sites, parents, subtrees and
// groups are written by hand from the shape of each builder sequence.

///|
fn span(line : Int32) -> @source.Span {
  { file: "a.mbt", start_line: line, start_col: 1, end_line: line, end_col: 9, }
}

///|
/// f: g(); g() — g has the body `if x > 0 { return 1 } else { return 0 }`,
/// expanded identically at both calls.
fn identical() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=span(1),
  )
  let call1 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(2),
  )
  let fn1 = b.add(call1, Call, Function(g), span(5))
  let if1 = b.add(fn1, Body, If(cond="x > 0"), span(6))
  ignore(b.add(if1, Then, Return(value=Some("1")), span(6)))
  ignore(b.add(if1, Else, Return(value=Some("0")), span(6)))
  let call2 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(3),
  )
  let fn2 = b.add(call2, Call, Function(g), span(5))
  let if2 = b.add(fn2, Body, If(cond="x > 0"), span(6))
  ignore(b.add(if2, Then, Return(value=Some("1")), span(6)))
  ignore(b.add(if2, Else, Return(value=Some("0")), span(6)))
  b.finish()
}

///|
/// f: g(); g() — g calls h, expanded at the first occurrence and only
/// `depth_limit` at the second, so the two expansions differ.
fn different() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let h = @graph.FnKey::new("m", "h")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=span(1),
  )
  let call1 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(2),
  )
  let fn1 = b.add(call1, Call, Function(g), span(5))
  let h1 = b.add(
    fn1,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    span(6),
  )
  let fnh = b.add(h1, Call, Function(h), span(8))
  ignore(b.add(fnh, Body, Return(value=Some("0")), span(8)))
  let call2 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(3),
  )
  let fn2 = b.add(call2, Call, Function(g), span(5))
  ignore(
    b.add(
      fn2,
      Body,
      Call(callee="h", resolution=DepthLimit(h), target=Known),
      span(6),
    ),
  )
  b.finish()
}

///|
/// A one-node graph whose root id and site are foreign to every other
/// graph here.
fn tiny() -> @graph.Graph {
  let f = @graph.FnKey::new("other", "f")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="other",
    package_path="other",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  ignore(root)
  b.finish()
}

///|
// oracle: A (hand-written ids and sites of the identical graph)
test "occurrences group every node by site, in pre-order" {
  let graph = identical()
  let index = @query.GraphIndex::new(graph)
  let nodes = graph.nodes().collect()
  let ifs = nodes.filter(n => n.kind() is If(..))
  assert_eq(ifs.length(), 2)
  // Both `if` nodes have the same site (the source place), different ids.
  assert_eq(ifs[0].site, ifs[1].site)
  assert_true(ifs[0].id != ifs[1].id)
  let occ = index.occurrences(ifs[0].site).collect()
  assert_eq(occ.length(), 2)
  assert_eq(occ[0].id, ifs[0].id)
  assert_eq(occ[1].id, ifs[1].id)
  // The root site occurs once; a foreign site never.
  assert_eq(index.occurrences(graph.root().site).count(), 1)
  assert_eq(index.occurrences(tiny().root().site).count(), 0)
}

///|
// oracle: A (hand-written parents and subtrees of the identical graph)
test "parent and subtree follow the tree" {
  let graph = identical()
  let index = @query.GraphIndex::new(graph)
  let nodes = graph.nodes().collect()
  let ifs = nodes.filter(n => n.kind() is If(..))
  // Parent of an `if` is its `Function` node; the root has no parent.
  let fn1 = index.parent(ifs[0].id).unwrap()
  assert_true(fn1.kind() is Function(_))
  assert_true(index.parent(graph.root().id) is None)
  // Subtree includes the node itself and is contiguous in pre-order.
  let sub = index.subtree(fn1.id).collect()
  assert_eq(sub.length(), 4)
  assert_eq(sub[0].id, fn1.id)
  inspect(
    sub.map(n => n.kind().name()).join(" "),
    content="fn if return return",
  )
  // A subtree can be reached by its id alone, not only by a node value.
  assert_eq(index.subtree(sub[1].id).count(), 3)
  // A foreign id names no node, so no parent and an empty subtree.
  assert_true(index.parent(tiny().root().id) is None)
  assert_eq(index.subtree(tiny().root().id).count(), 0)
}

///|
// oracle: A (hand-written grouping of the identical graph)
test "same expansions group identical callee subtrees" {
  let graph = identical()
  let index = @query.GraphIndex::new(graph)
  let calls = graph
    .nodes()
    .filter(n => n.kind() is Call(resolution=Expanded(_), ..))
    .collect()
  assert_eq(calls.length(), 2)
  let groups = index.same_expansions().collect()
  assert_eq(groups.length(), 1)
  let group = groups[0]
  assert_eq(group.representative(), calls[0].id)
  inspect(
    group.members().map(m => m.to_string()).join(" "),
    content="\{calls[0].id} \{calls[1].id}",
  )
}

///|
// oracle: A (hand-written grouping of the different graph: no group)
test "same expansions split callee subtrees whose resolutions differ" {
  let graph = different()
  let index = @query.GraphIndex::new(graph)
  let calls = graph
    .nodes()
    .filter(n => n.kind() is Call(callee="g", resolution=Expanded(_), ..))
    .collect()
  assert_eq(calls.length(), 2)
  assert_eq(index.same_expansions().count(), 0)
}

///|
// oracle: A (hand-written grouping of a graph with one expanded call: no
// group of one)
test "same expansions never emit a group of one" {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=span(1),
  )
  let call = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(2),
  )
  let body = b.add(call, Call, Function(g), span(3))
  ignore(b.add(body, Body, Return(value=Some("0")), span(3)))
  let index = @query.GraphIndex::new(b.finish())
  assert_eq(index.same_expansions().count(), 0)
}

///|
/// f: g(); g() with g's body `h()`, where the first h call is
/// `DepthLimit(a::b, c)` and the second `DepthLimit(a, b::c)`. The old
/// textual FnKey encoding collides ("a::b::c"), so the two g expansions must
/// remain distinct.
fn colliding_keys() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let h1 = @graph.FnKey::new("a::b", "c")
  let h2 = @graph.FnKey::new("a", "b::c")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=span(1),
  )
  let call1 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(2),
  )
  let fn1 = b.add(call1, Call, Function(g), span(4))
  ignore(
    b.add(
      fn1,
      Body,
      Call(callee="h", resolution=DepthLimit(h1), target=Known),
      span(5),
    ),
  )
  let call2 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(3),
  )
  let fn2 = b.add(call2, Call, Function(g), span(4))
  ignore(
    b.add(
      fn2,
      Body,
      Call(callee="h", resolution=DepthLimit(h2), target=Known),
      span(5),
    ),
  )
  b.finish()
}

///|
// oracle: A (the two FnKeys collide as text but are unequal, so the two
// expansions are not the same)
test "FnKey encoding collisions stay distinct in same-expansion grouping" {
  let graph = colliding_keys()
  let h1 = @graph.FnKey::new("a::b", "c")
  let h2 = @graph.FnKey::new("a", "b::c")
  assert_true(h1 != h2)
  assert_eq(h1.to_string(), h2.to_string())
  let index = @query.GraphIndex::new(graph)
  assert_eq(index.same_expansions().count(), 0)
}

///|
/// f: `if x > 0 { g() }` — `g` is expanded once, with its own test inside.
fn with_callee() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=span(1),
  )
  let if0 = b.add(root, Body, If(cond="x > 0"), span(2))
  let call = b.add(
    if0,
    Then,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(3),
  )
  let gfn = b.add(call, Call, Function(g), span(5))
  let gif = b.add(gfn, Body, If(cond="y > 0"), span(6))
  ignore(b.add(gif, Then, Return(value=Some("1")), span(6)))
  ignore(b.add(gif, Else, Return(value=Some("0")), span(6)))
  b.finish()
}

///|
/// f: `if x > 0 { f() }` — the recursive expansion has the same FnKey as the
/// root, so name-equality would wrongly keep its body.
fn recursive() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=span(1),
  )
  let if0 = b.add(root, Body, If(cond="x > 0"), span(2))
  let call = b.add(
    if0,
    Then,
    Call(callee="f", resolution=Expanded(f), target=Known),
    span(3),
  )
  let ffn = b.add(call, Call, Function(f), span(5))
  let inner = b.add(ffn, Body, If(cond="x > 0"), span(6))
  ignore(b.add(inner, Then, Return(value=Some("1")), span(6)))
  b.finish()
}

///|
fn local_kinds(index : @query.GraphIndex, id : @graph.NodeId) -> Array[String] {
  index.local_nodes(id).map(n => n.kind_name()).collect()
}

///|
// oracle: A (a nested Function subtree is a callee, not the caller's own)
test "local_nodes excludes an expanded callee's subtree" {
  let graph = with_callee()
  let index = @query.GraphIndex::new(graph)
  assert_eq(local_kinds(index, graph.root().id), ["fn", "if", "call"])
}

///|
// oracle: A (the recursive Function node has the same key as the root)
test "local_nodes excludes a recursive expansion even with the same key" {
  let graph = recursive()
  let index = @query.GraphIndex::new(graph)
  assert_eq(local_kinds(index, graph.root().id), ["fn", "if", "call"])
}

///|
// oracle: A (empty for an id that is not in the graph or is not a function)
test "local_nodes is empty for invalid or non-function inputs" {
  let graph = with_callee()
  let index = @query.GraphIndex::new(graph)
  let foreign = tiny().root().id
  assert_eq(local_kinds(index, foreign), [])
  // The `if` node is a test, not a function body.
  let ifs = graph.nodes().filter(n => n.kind() is If(..)).collect()
  assert_eq(local_kinds(index, ifs[0].id), [])
}
