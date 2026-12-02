// Structural rule tests. Expected findings are written by hand from the
// sample graphs and the rule definitions.

///|
fn span(line : Int32) -> @source.Span {
  { file: "a.mbt", start_line: line, start_col: 1, end_line: line, end_col: 9, }
}

///|
fn producer() -> @graph.Producer {
  {
    name: "rille",
    version: "0.0.2",
    commit: Known("abc"),
    module_commit: Known("def"),
  }
}

///|
/// f: two identical `if x > 0` and two identical `while x > 0` loops.
fn sample() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  let if1 = b.add(root, Body, If(cond="x > 0"), span(2))
  ignore(b.add(if1, Then, Return(value=Some("1")), span(2)))
  ignore(b.add(if1, Else, Return(value=Some("0")), span(2)))
  let if2 = b.add(root, Body, If(cond="x > 0"), span(3))
  ignore(b.add(if2, Then, Return(value=Some("2")), span(3)))
  ignore(b.add(if2, Else, Return(value=Some("0")), span(3)))
  let while1 = b.add(root, Body, While(cond="x > 0"), span(4))
  ignore(
    b.add(
      while1,
      Body,
      Call(callee="g", resolution=DepthLimit(g), target=Known),
      span(4),
    ),
  )
  let while2 = b.add(root, Body, While(cond="x > 0"), span(5))
  ignore(
    b.add(
      while2,
      Body,
      Call(callee="g", resolution=DepthLimit(g), target=Known),
      span(5),
    ),
  )
  b.finish()
}

///|
/// f: an `if` nested one decision deep.
fn nested() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  let if1 = b.add(root, Body, If(cond="x > 0"), span(2))
  let if2 = b.add(if1, Then, If(cond="y > 0"), span(3))
  ignore(b.add(if2, Then, Return(value=Some("1")), span(3)))
  b.finish()
}

///|
/// Runs one rule over a graph and returns its report.
fn run_rule(rule : @audit.Rule, graph : @graph.Graph) -> @audit.RuleReport {
  @audit.RuleSet::singleton(rule)
  .run(@audit.Subject::new(graph, producer()))
  .reports()
  .next()
  .unwrap()
  .report()
}

///|
/// The summaries of a rule's findings, joined.
fn summaries(rule : @audit.Rule, graph : @graph.Graph) -> String {
  run_rule(rule, graph).findings().map(f => f.summary()).join(" | ")
}

///|
// oracle: A (a threshold of 0 is rejected, a positive one is not)
test "thresholds are validated" {
  let a = try @structural.repeated_condition_text(min_length=0) catch {
    _ => "invalid"
  } noraise {
    _ => "ok"
  }
  assert_eq(a, "invalid")
  let b = try @structural.deep_nesting(min_depth=0) catch {
    _ => "invalid"
  } noraise {
    _ => "ok"
  }
  assert_eq(b, "invalid")
  let c = try @structural.decision_density(min_decisions=0) catch {
    _ => "invalid"
  } noraise {
    _ => "ok"
  }
  assert_eq(c, "invalid")
  let d = try @structural.repeated_condition_text(min_length=1) catch {
    _ => "invalid"
  } noraise {
    _ => "ok"
  }
  assert_eq(d, "ok")
}

///|
// oracle: A (the one repeated text, and none above its length)
test "repeated_condition_text compares normalized text, not bindings" {
  inspect(
    summaries(@structural.repeated_condition_text(min_length=1), sample()),
    content="condition `x > 0` repeats in f",
  )
  assert_eq(
    run_rule(@structural.repeated_condition_text(min_length=1), sample())
    .findings()
    .next()
    .unwrap()
    .occurrences()
    .count(),
    4,
  )
  inspect(
    summaries(@structural.repeated_condition_text(min_length=10), sample()),
    content="",
  )
}

///|
// oracle: A (the nested if is one decision deep)
test "deep_nesting finds tests below the threshold depth" {
  inspect(
    summaries(@structural.deep_nesting(min_depth=1), nested()),
    content="1 tests nested >= 1 deep in f",
  )
  inspect(
    summaries(@structural.deep_nesting(min_depth=2), nested()),
    content="",
  )
  inspect(
    summaries(@structural.deep_nesting(min_depth=1), sample()),
    content="",
  )
}

///|
// oracle: A (f makes four decisions)
test "decision_density counts a function's own tests" {
  inspect(
    summaries(@structural.decision_density(min_decisions=4), sample()),
    content="f makes 4 decisions",
  )
  inspect(
    summaries(@structural.decision_density(min_decisions=5), sample()),
    content="",
  )
}

///|
// oracle: A (both ifs have then/return and else/return)
test "similar_branch_shape compares projected branch shapes" {
  inspect(
    summaries(@structural.similar_branch_shape(), sample()),
    content="the branches of an if have the same shape | the branches of an if have the same shape",
  )
}

///|
// oracle: A (the two loops share one body shape)
test "similar_loop_shape compares projected loop bodies" {
  inspect(
    summaries(@structural.similar_loop_shape(), sample()),
    content="2 loops share a body shape",
  )
}

///|
/// f: if c { foo(); bar() } else { foo() } — the two branches share their
/// first child but differ after it.
fn trailing_branch() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let foo = @graph.FnKey::new("m", "foo")
  let bar = @graph.FnKey::new("m", "bar")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  let if_node = b.add(root, Body, If(cond="c"), span(2))
  ignore(
    b.add(
      if_node,
      Then,
      Call(callee="foo", resolution=DepthLimit(foo), target=Known),
      span(2),
    ),
  )
  ignore(
    b.add(
      if_node,
      Then,
      Call(callee="bar", resolution=DepthLimit(bar), target=Known),
      span(2),
    ),
  )
  ignore(
    b.add(
      if_node,
      Else,
      Call(callee="foo", resolution=DepthLimit(foo), target=Known),
      span(2),
    ),
  )
  b.finish()
}

///|
/// f: while c { foo(); bar() } and while c { foo() }.
fn trailing_loop() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let foo = @graph.FnKey::new("m", "foo")
  let bar = @graph.FnKey::new("m", "bar")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  let w1 = b.add(root, Body, While(cond="c"), span(2))
  ignore(
    b.add(
      w1,
      Body,
      Call(callee="foo", resolution=DepthLimit(foo), target=Known),
      span(2),
    ),
  )
  ignore(
    b.add(
      w1,
      Body,
      Call(callee="bar", resolution=DepthLimit(bar), target=Known),
      span(2),
    ),
  )
  let w2 = b.add(root, Body, While(cond="c"), span(3))
  ignore(
    b.add(
      w2,
      Body,
      Call(callee="foo", resolution=DepthLimit(foo), target=Known),
      span(3),
    ),
  )
  b.finish()
}

///|
/// f: if c { if a { }; g() } else { if b { g() } } — the two branches have
/// the same pre-order kind sequence (if, call) but different nesting.
fn nesting_differs() -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let g = @graph.FnKey::new("m", "g")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  let outer = b.add(root, Body, If(cond="c"), span(2))
  ignore(b.add(outer, Then, If(cond="a"), span(2)))
  ignore(
    b.add(
      outer,
      Then,
      Call(callee="g", resolution=DepthLimit(g), target=Known),
      span(2),
    ),
  )
  let inner = b.add(outer, Else, If(cond="b"), span(2))
  ignore(
    b.add(
      inner,
      Then,
      Call(callee="g", resolution=DepthLimit(g), target=Known),
      span(2),
    ),
  )
  b.finish()
}

///|
/// f: if c { g() } else { g() } with the then call expanded (its body holds
/// an `if`) and the else call at the depth limit. The expanded callee body
/// must not change the local branch shape.
fn callee_expansion() -> @graph.Graph raise @graph.GraphError {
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
  let if_node = b.add(root, Body, If(cond="c"), span(2))
  let call1 = b.add(
    if_node,
    Then,
    Call(callee="g", resolution=Expanded(g), target=Known),
    span(2),
  )
  let fn1 = b.add(call1, Call, Function(g), span(5))
  let inner = b.add(fn1, Body, If(cond="x"), span(6))
  ignore(b.add(inner, Then, Return(value=Some("1")), span(6)))
  ignore(
    b.add(
      if_node,
      Else,
      Call(callee="g", resolution=DepthLimit(g), target=Known),
      span(2),
    ),
  )
  b.finish()
}

///|
// oracle: A (the branches share only their first child, so they are not
// similar)
test "different trailing children break branch similarity" {
  inspect(
    summaries(@structural.similar_branch_shape(), trailing_branch()),
    content="",
  )
}

///|
// oracle: A (the loop bodies share only their first child, so they are not
// similar)
test "different trailing children break loop similarity" {
  inspect(
    summaries(@structural.similar_loop_shape(), trailing_loop()),
    content="",
  )
}

///|
// oracle: A (equal pre-order kinds but different nesting are not similar)
test "equal preorder kinds with different nesting are not similar" {
  inspect(
    summaries(@structural.similar_branch_shape(), nesting_differs()),
    content="",
  )
}

///|
// oracle: A (expanding a callee does not change the local branch shape)
test "an expanded callee does not change a local branch shape" {
  inspect(
    summaries(@structural.similar_branch_shape(), callee_expansion()),
    content="the branches of an if have the same shape",
  )
}
