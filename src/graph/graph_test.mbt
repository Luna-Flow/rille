///|
fn span(line : Int32) -> @source.Span {
  { file: "a.mbt", start_line: line, start_col: 1, end_line: line, end_col: 9, }
}

///|
/// f: if x { g() } else { return 0 }, with g expanded and
/// g: match y { 1 => () ; _ if y > 2 => () }.
fn sample() -> @graph.Graph raise @graph.GraphError {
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
  let test_if = b.add(root, Body, If(cond="x"), span(2))
  let call = b.add(
    test_if,
    Then,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(2),
  )
  let body = b.add(call, Call, Function(g), span(5))
  let m = b.add(body, Body, Match(scrutinee="y"), span(6))
  ignore(b.add(m, Arm, Arm(pattern="1"), span(7)))
  let guarded = b.add(m, Arm, Arm(pattern="_"), span(8))
  ignore(b.add(guarded, Guard, ArmGuard(cond="y > 2"), span(8)))
  ignore(b.add(test_if, Else, Return(value=Some("0")), span(3)))
  b.finish()
}

///|
// oracle: A (ids and sites written by hand from the shape of the sample)
test "ids and sites come from the shape" {
  let graph = sample()
  inspect(
    graph
    .nodes()
    .map(n => "\{n.id} | \{n.site} | \{n.kind().name()}")
    .join("\n"),
    content=(
      #|m::f | m::f | fn
      #|m::f/body0 | m::f#body0 | if
      #|m::f/body0/then0 | m::f#body0/then0 | call
      #|m::f/body0/then0/call0 | m::g | fn
      #|m::f/body0/then0/call0/body0 | m::g#body0 | match
      #|m::f/body0/then0/call0/body0/arm0 | m::g#body0/arm0 | arm
      #|m::f/body0/then0/call0/body0/arm1 | m::g#body0/arm1 | arm
      #|m::f/body0/then0/call0/body0/arm1/guard0 | m::g#body0/arm1/guard0 | arm_guard
      #|m::f/body0/else0 | m::f#body0/else0 | return
    ),
  )
}

///|
// oracle: A (hand-written structure of the sample)
test "lookups, children, tests" {
  let graph = sample()
  assert_eq(graph.length(), 9)
  let root = graph.root()
  assert_true(root.kind() is Function(_))
  let ids = graph.nodes().map(n => n.id).collect()
  for id in ids {
    assert_true(graph.node(id) is Some(n) && n.id == id)
  }
  let test_if = graph.children(root).collect()
  assert_eq(test_if.length(), 1)
  inspect(
    graph
    .children(test_if[0].1)
    .map(c => "\{c.0.name()}:\{c.1.kind().name()}")
    .join(" "),
    content="then:call else:return",
  )
  inspect(
    graph.tests().map(n => n.kind().name()).join(" "),
    content="if match arm_guard",
  )
}

///|
// oracle: A (pre-order rule: a closed node takes no more children)
test "builder keeps pre-order and rejects foreign parents" {
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=@graph.FnKey::new("m", "f"),
    span=span(1),
  )
  let a = b.add(root, Body, If(cond="a"), span(2))
  ignore(b.add(a, Then, Panic, span(3)))
  // Adding to the root closes `a` and its child.
  ignore(b.add(root, Body, If(cond="b"), span(4)))
  let closed = try b.add(a, Else, Panic, span(5)) catch {
    e => Err(e)
  } noraise {
    id => Ok(id)
  }
  assert_true(closed is Err(ClosedParent(_)))
  let (other, other_root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="h",
    depth=0,
    target="native",
    root=@graph.FnKey::new("m", "h"),
    span=span(1),
  )
  ignore(other)
  let foreign = try b.add(other_root, Body, Panic, span(6)) catch {
    e => Err(e)
  } noraise {
    id => Ok(id)
  }
  assert_true(foreign is Err(UnknownParent(_)))
  // A finished graph does not change when the builder goes on.
  let before = b.finish()
  ignore(b.add(root, Body, Panic, span(7)))
  assert_eq(before.length(), 4)
  assert_eq(before.root().edges().count(), 2)
}

///|
// oracle: A (hand-written JSON document)
test "json document" {
  json_inspect(sample(), content={
    "schema": "rille.graph/1",
    "module": "m",
    "package": "m",
    "entry": "f",
    "depth": 1,
    "target": "native",
    "root": "m::f",
    "nodes": [
      {
        "id": "m::f",
        "site": "m::f",
        "kind": "fn",
        "function": "m::f",
        "span": { "file": "a.mbt", "start": [1, 1], "end": [1, 9] },
        "edges": [{ "kind": "body", "to": "m::f/body0" }],
      },
      {
        "id": "m::f/body0",
        "site": "m::f#body0",
        "kind": "if",
        "cond": "x",
        "span": { "file": "a.mbt", "start": [2, 1], "end": [2, 9] },
        "edges": [
          { "kind": "then", "to": "m::f/body0/then0" },
          { "kind": "else", "to": "m::f/body0/else0" },
        ],
      },
      {
        "id": "m::f/body0/then0",
        "site": "m::f#body0/then0",
        "kind": "call",
        "callee": "g",
        "resolution": { "status": "expanded", "target": "m::g" },
        "span": { "file": "a.mbt", "start": [2, 1], "end": [2, 9] },
        "edges": [{ "kind": "call", "to": "m::f/body0/then0/call0" }],
      },
      {
        "id": "m::f/body0/then0/call0",
        "site": "m::g",
        "kind": "fn",
        "function": "m::g",
        "span": { "file": "a.mbt", "start": [5, 1], "end": [5, 9] },
        "edges": [{ "kind": "body", "to": "m::f/body0/then0/call0/body0" }],
      },
      {
        "id": "m::f/body0/then0/call0/body0",
        "site": "m::g#body0",
        "kind": "match",
        "scrutinee": "y",
        "span": { "file": "a.mbt", "start": [6, 1], "end": [6, 9] },
        "edges": [
          { "kind": "arm", "to": "m::f/body0/then0/call0/body0/arm0" },
          { "kind": "arm", "to": "m::f/body0/then0/call0/body0/arm1" },
        ],
      },
      {
        "id": "m::f/body0/then0/call0/body0/arm0",
        "site": "m::g#body0/arm0",
        "kind": "arm",
        "pattern": "1",
        "span": { "file": "a.mbt", "start": [7, 1], "end": [7, 9] },
        "edges": [],
      },
      {
        "id": "m::f/body0/then0/call0/body0/arm1",
        "site": "m::g#body0/arm1",
        "kind": "arm",
        "pattern": "_",
        "span": { "file": "a.mbt", "start": [8, 1], "end": [8, 9] },
        "edges": [
          { "kind": "guard", "to": "m::f/body0/then0/call0/body0/arm1/guard0" },
        ],
      },
      {
        "id": "m::f/body0/then0/call0/body0/arm1/guard0",
        "site": "m::g#body0/arm1/guard0",
        "kind": "arm_guard",
        "cond": "y > 2",
        "span": { "file": "a.mbt", "start": [8, 1], "end": [8, 9] },
        "edges": [],
      },
      {
        "id": "m::f/body0/else0",
        "site": "m::f#body0/else0",
        "kind": "return",
        "value": "0",
        "span": { "file": "a.mbt", "start": [3, 1], "end": [3, 9] },
        "edges": [],
      },
    ],
  })
}

///|
// oracle: A (hand-written names and messages)
test "kinds, resolutions and reasons in json" {
  let kinds : Array[@graph.NodeKind] = [
    Function(@graph.FnKey::new("m", "f")),
    If(cond="c"),
    Guard(cond="c"),
    Match(scrutinee="s"),
    Arm(pattern="p"),
    ArmGuard(cond="c"),
    While(cond="c"),
    For(cond=None),
    ForIn(binders="x", iterable="xs"),
    Try,
    Return(value=None),
    Raise(value="e"),
    Abort(args="\"m\""),
    Panic,
    Call(callee="g", resolution=Local(name="g"), target=Known),
    Closure(text="fn"),
  ]
  inspect(
    kinds.map(k => k.name()).join(" "),
    content="fn if guard match arm arm_guard while for for_in try return raise abort panic call closure",
  )
  inspect(
    kinds.filter(k => k.is_test()).map(k => k.name()).join(" "),
    content="if guard match arm_guard while for for_in try",
  )
  inspect(
    kinds.filter(k => k.is_exit()).map(k => k.name()).join(" "),
    content="return raise abort panic",
  )
  let edges : Array[@graph.EdgeKind] = [
    Body,
    Cond,
    Then,
    Else,
    Arm,
    Guard,
    Call,
    Return,
  ]
  inspect(
    edges.map(k => k.name()).join(" "),
    content="body cond then else arm guard call return",
  )
  let key = @graph.FnKey::new("m", "T::m")
  let reasons : Array[@graph.Unresolved] = [
    UntypedReceiver(method_name="m", candidates=[key]),
    MissingMethod(type_name="Int", method_name="max", package_path="m"),
    NoDefinition(name="f", package_path="m"),
    NotImported(package_alias="p", package_path="m"),
    OutsideModule(package_path="moonbitlang/core/int"),
    Ambiguous(name="f", definitions=[(key, span(1)), (key, span(2))]),
    ExpressionCallee,
    ExternStub(key),
  ]
  inspect(
    reasons.map(r => "\{r.code()}: \{r.message()}").join("\n"),
    content=(
      #|untyped_receiver: method `m` on a value whose type is not written
      #|missing_method: no method `Int::max` in m (a trait method or a type outside the module)
      #|no_definition: no definition of `f` in m
      #|not_imported: package alias @p is not imported by m
      #|outside_module: package moonbitlang/core/int is outside the module or cannot be read
      #|ambiguous: 2 definitions of `f`
      #|expression_callee: the callee is an expression
      #|extern_stub: m::T::m is an extern stub
    ),
  )
}

///|
// oracle: A (hand-written JSON of one marked call)
test "a call into a file of unknown target condition" {
  let key = @graph.FnKey::new("m", "g")
  let span : @source.Span = {
    file: "a.mbt",
    start_line: 2,
    start_col: 3,
    end_line: 2,
    end_col: 6,
  }
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=@graph.FnKey::new("m", "f"),
    span~,
  )
  let call = b.add(
    root,
    Body,
    Call(callee="g", resolution=DepthLimit(key), target=Unknown(file="b.mbt")),
    span,
  )
  json_inspect(b.finish().node(call).unwrap(), content={
    "id": "m::f/body0",
    "site": "m::f#body0",
    "kind": "call",
    "callee": "g",
    "resolution": { "status": "depth_limit", "target": "m::g" },
    "target_unknown": "b.mbt",
    "span": { "file": "a.mbt", "start": [2, 3], "end": [2, 6] },
    "edges": [],
  })
}

///|
// oracle: A (hand-written fields of the producer object)
test "document names its producer" {
  let producer : @graph.Producer = {
    name: "rille",
    version: "0.1.0",
    commit: Known("abc"),
    module_commit: Unknown(reason="no git checkout"),
  }
  let doc = sample().document(producer)
  guard doc is Object(fields) else { fail("not an object") }
  inspect(
    fields.keys().collect().join(" "),
    content="schema producer module package entry depth target root nodes",
  )
  json_inspect(fields.get("producer").unwrap(), content={
    "name": "rille",
    "version": "0.1.0",
    "commit": "abc",
    "module": "m",
    "module_commit": null,
    "module_commit_unknown": "no git checkout",
  })
  inspect(
    producer.summary(sample()),
    content="rille 0.1.0 (commit abc); module m (commit unknown: no git checkout); package m; entry f; depth 1; target native",
  )
}

///|
// oracle: A (the text is the one given; JSON never cuts)
test "json carries the full text" {
  let cond = "x > 0 && ".repeat(30) + "y"
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=@graph.FnKey::new("m", "f"),
    span=span(1),
  )
  let id = b.add(root, Body, If(cond~), span(2))
  guard b.finish().node(id).unwrap().to_json() is Object(fields) else {
    fail("not an object")
  }
  assert_eq(fields.get("cond"), Some(Json::string(cond)))
}
