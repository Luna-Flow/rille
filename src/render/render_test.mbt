///|
fn at(line : Int32) -> @source.Span {
  {
    file: "src/a.mbt",
    start_line: line,
    start_col: 3,
    end_line: line,
    end_col: 9,
  }
}

///|
/// f(x): guard x != 0 else { panic() }
///       if x > "0" { g(x) } else { return h(x) }
/// g(x): match x { 1 => () ; _ if x > 2 => () }
/// h is unresolved; its definition file has an unknown target condition.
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
    span=at(1),
  )
  let guard_node = b.add(root, Body, Guard(cond="x != 0"), at(2))
  ignore(b.add(guard_node, Else, Panic, at(2)))
  let test_if = b.add(root, Body, If(cond="x > \"0\""), at(3))
  let call_g = b.add(
    test_if,
    Then,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(3),
  )
  let body_g = b.add(call_g, Call, Function(g), at(7))
  let m = b.add(body_g, Body, Match(scrutinee="x"), at(8))
  ignore(b.add(m, Arm, Arm(pattern="1"), at(9)))
  let guarded = b.add(m, Arm, Arm(pattern="_"), at(10))
  ignore(b.add(guarded, Guard, ArmGuard(cond="x > 2"), at(10)))
  let ret = b.add(test_if, Else, Return(value=Some("h(\n    x)")), at(4))
  ignore(
    b.add(
      ret,
      Return,
      Call(
        callee="h",
        resolution=Unresolved(NoDefinition(name="h", package_path="m")),
        target=Unknown(file="src/b.mbt"),
      ),
      at(4),
    ),
  )
  b.finish()
}

///|
// oracle: A (hand-written tree of the sample)
test "text tree" {
  inspect(
    @render.text_tree(sample()),
    content=(
      #|fn f  [src/a.mbt:1:3]
      #|  T1 guard x != 0  :2
      #|    else: panic  :2
      #|  T2 if x > "0"  :3
      #|    then: call g  -> m::g  :3
      #|      call: fn g  [src/a.mbt:7:3]
      #|        T3 match x  :8
      #|          arm: arm 1  :9
      #|          arm: arm _  :10
      #|            guard: T4 arm_guard x > 2  :10
      #|    else: return h( x)  :4
      #|      return: call h  unresolved: no definition of `h` in m [target condition of src/b.mbt unknown]  :4
      #|
    ),
  )
}

///|
// oracle: A (hand-written list of the sample's tests)
test "test list" {
  inspect(
    @render.test_list(sample()),
    content=(
      #|T1	guard	src/a.mbt:2	x != 0	f
      #|T2	if	src/a.mbt:3	x > "0"	f
      #|T3	match	src/a.mbt:8	x	g
      #|T4	arm_guard	src/a.mbt:10	x > 2	g
      #|
    ),
  )
}

///|
// oracle: A (hand-written Mermaid of the sample)
test "mermaid" {
  inspect(
    @render.mermaid(sample()),
    content=(
      #|flowchart TD
      #|  n0("fn f :1")
      #|  n1{"T1 guard x != 0 :2"}
      #|  n2(["panic :2"])
      #|  n3{"T2 if x #gt; #quot;0#quot; :3"}
      #|  n4["call g :3"]
      #|  n5("fn g :7")
      #|  n6{"T3 match x :8"}
      #|  n7["arm 1 :9"]
      #|  n8["arm _ :10"]
      #|  n9{"T4 arm_guard x #gt; 2 :10"}
      #|  n10(["return h( x) :4"])
      #|  n11["call h :4"]
      #|  n0 -->|body| n1
      #|  n0 -->|body| n3
      #|  n1 -->|else| n2
      #|  n3 -->|then| n4
      #|  n3 -->|else| n10
      #|  n4 -->|call| n5
      #|  n5 -->|body| n6
      #|  n6 -->|arm| n7
      #|  n6 -->|arm| n8
      #|  n8 -->|guard| n9
      #|  n10 -->|return| n11
      #|
    ),
  )
}

///|
// oracle: A (hand-written DOT of the sample)
test "dot" {
  inspect(
    @render.dot(sample()),
    content=(
      #|digraph rille {
      #|  rankdir=TB;
      #|  node [shape=box, fontname="Helvetica", fontsize=10];
      #|  n0 [label="fn f
      #|:1", style=rounded];
      #|  n1 [label="T1 guard x != 0
      #|:2", shape=diamond];
      #|  n2 [label="panic
      #|:2", shape=ellipse];
      #|  n3 [label="T2 if x > \"0\"
      #|:3", shape=diamond];
      #|  n4 [label="call g
      #|:3"];
      #|  n5 [label="fn g
      #|:7", style=rounded];
      #|  n6 [label="T3 match x
      #|:8", shape=diamond];
      #|  n7 [label="arm 1
      #|:9"];
      #|  n8 [label="arm _
      #|:10"];
      #|  n9 [label="T4 arm_guard x > 2
      #|:10", shape=diamond];
      #|  n10 [label="return h( x)
      #|:4", shape=ellipse];
      #|  n11 [label="call h
      #|:4", style=dashed];
      #|  n0 -> n1 [label="body"];
      #|  n0 -> n3 [label="body"];
      #|  n1 -> n2 [label="else"];
      #|  n3 -> n4 [label="then"];
      #|  n3 -> n10 [label="else"];
      #|  n4 -> n5 [label="call"];
      #|  n5 -> n6 [label="body"];
      #|  n6 -> n7 [label="arm"];
      #|  n6 -> n8 [label="arm"];
      #|  n8 -> n9 [label="guard"];
      #|  n10 -> n11 [label="return"];
      #|}
      #|
    ),
  )
}

///|
// oracle: A (hand-written comment lines of each format)
test "a producer is a comment on the first line" {
  let producer : @graph.Producer = {
    name: "rille",
    version: "0.1.0",
    commit: Unknown(reason="not embedded"),
    module_commit: Known("abc"),
  }
  let graph = sample()
  let summary = "rille 0.1.0 (commit unknown: not embedded); module m (commit abc); package m; entry f; depth 1; target native"
  let first = (text : String) => text.split("\n").next().unwrap().to_owned()
  assert_eq(first(@render.test_list(graph, producer~)), "# \{summary}")
  assert_eq(first(@render.text_tree(graph, producer~)), "# \{summary}")
  assert_eq(first(@render.mermaid(graph, producer~)), "%% \{summary}")
  assert_eq(first(@render.dot(graph, producer~)), "// \{summary}")
  // the rest is the rendering without a producer
  assert_eq(
    @render.test_list(graph, producer~),
    "# \{summary}\n" + @render.test_list(graph),
  )
}

///|
/// f: if <a condition of 100 characters> { return 1 }
fn long_condition_graph() -> (@graph.Graph, String) raise @graph.GraphError {
  let cond = "a_long_name_0 && ".repeat(5) +
    "a_long_name_5_and_then_some_more_text_x"
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=@graph.FnKey::new("m", "f"),
    span=at(1),
  )
  ignore(b.add(root, Body, If(cond~), at(2)))
  (b.finish(), cond)
}

///|
// oracle: A (cuts counted by hand: 124 characters; 4 * 17 + 12 = 80)
test "width: cut at 80 by default, at the given width, or not at all" {
  let (graph, cond) = long_condition_graph()
  assert_eq(cond.length(), 124)
  inspect(
    @render.test_list(graph),
    content="T1\tif\tsrc/a.mbt:2\ta_long_name_0 && a_long_name_0 && a_long_name_0 && a_long_name_0 && a_long_name_...\tf\n",
  )
  inspect(
    @render.test_list(graph, cut=Width(13)),
    content="T1\tif\tsrc/a.mbt:2\ta_long_name_0...\tf\n",
  )
  assert_eq(
    @render.test_list(graph, cut=Full),
    "T1\tif\tsrc/a.mbt:2\t\{cond}\tf\n",
  )
  assert_true(@render.text_tree(graph, cut=Full).contains(cond))
  assert_true(@render.dot(graph, cut=Full).contains(cond))
  assert_true(@render.mermaid(graph, cut=Full).contains(cond))
  assert_false(@render.mermaid(graph).contains(cond))
}

///|
/// f: guard x != 0 else { panic() }; g(); g() — g has the body
/// `if x > 0 { return 1 } else { return 0 }` and is expanded identically at
/// both calls.
fn fold_sample() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=1,
    target="native",
    root=f,
    span=at(1),
  )
  let guard_node = b.add(root, Body, Guard(cond="x != 0"), at(2))
  ignore(b.add(guard_node, Else, Panic, at(2)))
  let call1 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(3),
  )
  let fn1 = b.add(call1, Call, Function(g), at(7))
  let if1 = b.add(fn1, Body, If(cond="x > 0"), at(8))
  ignore(b.add(if1, Then, Return(value=Some("1")), at(8)))
  ignore(b.add(if1, Else, Return(value=Some("0")), at(8)))
  let call2 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(4),
  )
  let fn2 = b.add(call2, Call, Function(g), at(7))
  let if2 = b.add(fn2, Body, If(cond="x > 0"), at(8))
  ignore(b.add(if2, Then, Return(value=Some("1")), at(8)))
  ignore(b.add(if2, Else, Return(value=Some("0")), at(8)))
  b.finish()
}

///|
// oracle: A (hand-written list of the fold sample: T1 in f, T2/T3 the two
// copies of g's `if`)
test "fold collapses a repeated expansion to a reference line" {
  let graph = fold_sample()
  inspect(
    @render.test_list(graph),
    content=(
      #|T1	guard	src/a.mbt:2	x != 0	f
      #|T2	if	src/a.mbt:8	x > 0	g
      #|T3	if	src/a.mbt:8	x > 0	g
      #|
    ),
  )
  inspect(
    @render.test_list_view(graph, fold=true),
    content=(
      #|T1	guard	src/a.mbt:2	x != 0	f
      #|T2	if	src/a.mbt:8	x > 0	g
      #|T3	same as T2	g	call at src/a.mbt:4
      #|
    ),
  )
  // The default is the full list; explicit no-options is byte-identical.
  assert_eq(@render.test_list(graph), @render.test_list_view(graph))
  assert_eq(
    @render.test_list(graph),
    @render.test_list_view(graph, fold=false, hide=[]),
  )
}

///|
// oracle: A (hand-written list with g hidden: numbering is the full
// graph's, and a summary line says what was hidden)
test "hide drops the named function's tests and says what it hid" {
  let graph = fold_sample()
  inspect(
    @render.test_list_view(graph, hide=["g"]),
    content=(
      #|T1	guard	src/a.mbt:2	x != 0	f
      #|hidden: 2 tests in g (--hide)
      #|
    ),
  )
  inspect(
    @render.test_list_view(graph, hide=["f"]),
    content=(
      #|T2	if	src/a.mbt:8	x > 0	g
      #|T3	if	src/a.mbt:8	x > 0	g
      #|hidden: 1 tests in f (--hide)
      #|
    ),
  )
}

///|
// oracle: A (folding never references hidden callee tests; the hidden count
// is independent of folding)
test "fold and hide compose: hide the callee" {
  let graph = fold_sample()
  inspect(
    @render.test_list_view(graph, fold=true, hide=["g"]),
    content=(
      #|T1	guard	src/a.mbt:2	x != 0	f
      #|hidden: 2 tests in g (--hide)
      #|
    ),
  )
}

///|
// oracle: A (the callee is visible, so the repeat folds; the hidden caller
// test is only counted)
test "fold and hide compose: hide the caller" {
  let graph = fold_sample()
  inspect(
    @render.test_list_view(graph, fold=true, hide=["f"]),
    content=(
      #|T2	if	src/a.mbt:8	x > 0	g
      #|T3	same as T2	g	call at src/a.mbt:4
      #|hidden: 1 tests in f (--hide)
      #|
    ),
  )
}

///|
/// f: g(); g() with g's body `h()`, h's body `if x > 0 { ... }`. The outer
/// repeat folds; the inner h repeat is inside the folded member and is never
/// referenced.
fn nested_fold() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let h = @graph.FnKey::new("m", "h")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=2,
    target="native",
    root=f,
    span=at(1),
  )
  let call_g1 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(2),
  )
  let fn_g1 = b.add(call_g1, Call, Function(g), at(4))
  let call_h1 = b.add(
    fn_g1,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    at(5),
  )
  let fn_h1 = b.add(call_h1, Call, Function(h), at(7))
  let if1 = b.add(fn_h1, Body, If(cond="x > 0"), at(8))
  ignore(b.add(if1, Then, Return(value=Some("1")), at(8)))
  ignore(b.add(if1, Else, Return(value=Some("0")), at(8)))
  let call_g2 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(3),
  )
  let fn_g2 = b.add(call_g2, Call, Function(g), at(4))
  let call_h2 = b.add(
    fn_g2,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    at(5),
  )
  let fn_h2 = b.add(call_h2, Call, Function(h), at(7))
  let if2 = b.add(fn_h2, Body, If(cond="x > 0"), at(8))
  ignore(b.add(if2, Then, Return(value=Some("1")), at(8)))
  ignore(b.add(if2, Else, Return(value=Some("0")), at(8)))
  b.finish()
}

///|
// oracle: A (the outer repeat folds; the inner repeat inside the folded
// member is not emitted as a second reference)
test "nested repeated expansions fold conservatively" {
  let graph = nested_fold()
  inspect(
    @render.test_list_view(graph, fold=true),
    content=(
      #|T1	if	src/a.mbt:8	x > 0	h
      #|T2	same as T1	g	call at src/a.mbt:3
      #|
    ),
  )
}

///|
/// f: g(); g() with g's body `h(); h()`, h's body `if x > 0 { ... }`. The
/// inner h repeats fold first, which makes the outer g representative
/// partially represented, so the outer g repeat must not fold.
fn nested_partial() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let h = @graph.FnKey::new("m", "h")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=2,
    target="native",
    root=f,
    span=at(1),
  )
  let g1 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(2),
  )
  let gn1 = b.add(g1, Call, Function(g), at(3))
  let ha = b.add(
    gn1,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    at(4),
  )
  let hna = b.add(ha, Call, Function(h), at(8))
  let ifa = b.add(hna, Body, If(cond="x > 0"), at(9))
  ignore(b.add(ifa, Then, Return(value=Some("1")), at(9)))
  ignore(b.add(ifa, Else, Return(value=Some("0")), at(9)))
  let hb = b.add(
    gn1,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    at(5),
  )
  let hnb = b.add(hb, Call, Function(h), at(8))
  let ifb = b.add(hnb, Body, If(cond="x > 0"), at(9))
  ignore(b.add(ifb, Then, Return(value=Some("1")), at(9)))
  ignore(b.add(ifb, Else, Return(value=Some("0")), at(9)))
  let g2 = b.add(
    root,
    Body,
    Call(callee="g", resolution=Expanded(g), target=Known),
    at(3),
  )
  let gn2 = b.add(g2, Call, Function(g), at(3))
  let hc = b.add(
    gn2,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    at(6),
  )
  let hnc = b.add(hc, Call, Function(h), at(8))
  let ifc = b.add(hnc, Body, If(cond="x > 0"), at(9))
  ignore(b.add(ifc, Then, Return(value=Some("1")), at(9)))
  ignore(b.add(ifc, Else, Return(value=Some("0")), at(9)))
  let hd = b.add(
    gn2,
    Body,
    Call(callee="h", resolution=Expanded(h), target=Known),
    at(7),
  )
  let hnd = b.add(hd, Call, Function(h), at(8))
  let ifd = b.add(hnd, Body, If(cond="x > 0"), at(9))
  ignore(b.add(ifd, Then, Return(value=Some("1")), at(9)))
  ignore(b.add(ifd, Else, Return(value=Some("0")), at(9)))
  b.finish()
}

///|
// oracle: A (the inner h repeats fold; the outer g repeat is left expanded
// because its representative's T2 was folded away)
test "nested folds with a partially represented representative stay conservative" {
  let graph = nested_partial()
  inspect(
    @render.test_list_view(graph, fold=true),
    content=(
      #|T1	if	src/a.mbt:9	x > 0	h
      #|T2	same as T1	h	call at src/a.mbt:5
      #|T3	same as T1	h	call at src/a.mbt:6
      #|T4	same as T1	h	call at src/a.mbt:7
      #|
    ),
  )
}
