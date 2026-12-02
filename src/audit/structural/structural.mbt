// Experimental structural rules: the structural forms of D1, D4, D17, D6
// and D15. Every finding here is a structural hypothesis — an observation
// to read, never a proof of a defect or a rewrite. Each rule scopes to a
// function's own sites, so an expanded callee's decisions are not counted
// as the caller's complexity.

///|
/// A threshold of a structural rule is out of range.
pub suberror RuleArgError {
  /// `value` is not allowed for `what`.
  InvalidThreshold(what~ : String, value~ : Int32)
}

///|
pub impl Show for RuleArgError with fn output(self, logger) {
  match self {
    InvalidThreshold(what~, value~) =>
      logger.write_string("\{what} needs a value > 0, got \{value}")
  }
}

///|
/// Collapses each run of white space to one space and trims. This is the
/// normalization recorded in rule versions.
fn normalize(text : String) -> String {
  let buf = StringBuilder()
  let mut started = false
  let mut pending_space = false
  for c in text {
    if c == ' ' || c == '\n' || c == '\t' || c == '\r' {
      if started {
        pending_space = true
      }
      continue
    }
    if pending_space {
      buf.write_char(' ')
      pending_space = false
    }
    buf.write_char(c)
    started = true
  }
  buf.to_string()
}

///|
/// The text a test decides on: the condition, scrutinee or iterable.
fn condition_text(kind : @graph.NodeKind) -> String {
  match kind {
    If(cond~) | Guard(cond~) | ArmGuard(cond~) | While(cond~) => cond
    Match(scrutinee~) => scrutinee
    For(cond~) => cond.unwrap_or("")
    ForIn(binders~, iterable~) => "\{binders} in \{iterable}"
    _ => ""
  }
}

///|
/// Every function node (the root and every expanded callee), in pre-order,
/// with its key.
fn functions(graph : @graph.Graph) -> Array[(@graph.Node, @graph.FnKey)] {
  graph
  .nodes()
  .filter_map(n => {
    match n.kind() {
      Function(key) => Some((n, key))
      _ => None
    }
  })
  .collect()
}

///|
/// A function's own test nodes: tests in its subtree whose site is in that
/// function, so an expanded callee's decisions are not counted.
fn own_tests(
  index : @query.GraphIndex,
  function : @graph.Node,
  key : @graph.FnKey,
) -> Array[@graph.Node] {
  index
  .subtree(function.id)
  .filter(n => n.kind().is_test() && n.site.function == key)
  .collect()
}

///|
/// A function's own test nodes with their nesting depth: the number of test
/// nodes strictly between the function body and the test. A test directly
/// in the body has depth 0.
fn own_test_depths(
  graph : @graph.Graph,
  function : @graph.Node,
  key : @graph.FnKey,
) -> Array[(@graph.Node, Int32)] {
  let out = []
  fn visit(node : @graph.Node, depth : Int32) -> Unit {
    if node.site.function == key {
      if node.kind().is_test() {
        out.push((node, depth))
      }
      let next = if node.kind().is_test() { depth + 1 } else { depth }
      for child in graph.children(node) {
        visit(child.1, next)
      }
    }
  }
  visit(function, 0)
  out
}

///|
/// Makes a finding when it can; `None` for empty or invalid anchors.
fn try_finding(
  subject : @audit.Subject,
  anchors : Array[@graph.NodeId],
  summary : String,
  evidence : String,
) -> @audit.Finding? {
  let finding = @audit.Finding::new(subject, anchors~, summary~, evidence~) catch {
    _ => return None
  }
  Some(finding)
}

///|
/// A token of a projected shape: a node kind entry, an edge to a child, or
/// the end of a subtree. The ordered forest of tokens captures nesting,
/// child ordering and edge kinds; it is not a semantic IR.
#derive(Eq, Hash)
priv enum ShapeToken {
  Enter(String)
  Edge(@graph.EdgeKind)
  Leave
}

///|
/// Appends the structural encoding of `node`'s subtree to `out`. Expanded
/// callee bodies (under the `call` edge) are excluded, so a callee's
/// decisions never affect a local shape.
fn append_shape(
  graph : @graph.Graph,
  node : @graph.Node,
  out : Array[ShapeToken],
) -> Unit {
  out.push(Enter(node.kind().name()))
  for child in graph.children(node) {
    let (edge, child_node) = child
    if edge is Call {
      continue
    }
    out.push(Edge(edge))
    append_shape(graph, child_node, out)
  }
  out.push(Leave)
}

///|
/// The ordered forest of the children of `parent` under `edge_kind`. The
/// graph cannot distinguish every source-level empty branch from an absent
/// branch, and for a C-style `for` the `Body` projection includes the update
/// expressions, so a projection is a shape, not the source body.
fn forest_shape(
  graph : @graph.Graph,
  parent : @graph.Node,
  edge_kind : @graph.EdgeKind,
) -> Array[ShapeToken] {
  let out : Array[ShapeToken] = []
  for child in graph.children(parent) {
    if child.0 == edge_kind {
      append_shape(graph, child.1, out)
    }
  }
  out
}

///|
/// D1, structural form: tests of one function whose normalized condition
/// text repeats. Compares exact collapsed text, never binding identity.
/// `min_length` is the smallest normalized length that counts.
pub fn repeated_condition_text(
  min_length~ : Int32,
) -> @audit.Rule raise RuleArgError {
  guard min_length >= 1 else {
    raise InvalidThreshold(what="min_length", value=min_length)
  }
  @audit.Rule::new(
    id="structural/repeated_condition_text",
    version="1;min_length=\{min_length}",
    check=subject => repeated_condition_check(subject, min_length),
  )
}

///|
fn repeated_condition_check(
  subject : @audit.Subject,
  min_length : Int32,
) -> @audit.RuleReport {
  let graph = subject.graph()
  let findings = []
  for (function, key) in functions(graph) {
    let by_text : Map[String, Array[@graph.NodeId]] = Map([])
    for node in own_tests(subject.index(), function, key) {
      let text = normalize(condition_text(node.kind()))
      if text.length() >= min_length {
        match by_text.get(text) {
          Some(arr) => arr.push(node.id)
          None => by_text[text] = [node.id]
        }
      }
    }
    let name = key.name
    for text, anchors in by_text {
      if anchors.length() >= 2 {
        match
          try_finding(
            subject,
            anchors,
            "condition `\{text}` repeats in \{name}",
            "identical normalized condition text, not binding equality",
          ) {
          Some(finding) => findings.push(finding)
          None => ()
        }
      }
    }
  }
  @audit.RuleReport::complete(findings)
}

///|
/// D4, structural form: tests of one function nested at least `min_depth`
/// decisions deep. A metric, not a flaw. A test directly in the function
/// body is depth 0.
pub fn deep_nesting(min_depth~ : Int32) -> @audit.Rule raise RuleArgError {
  guard min_depth >= 1 else {
    raise InvalidThreshold(what="min_depth", value=min_depth)
  }
  @audit.Rule::new(
    id="structural/deep_nesting",
    version="1;min_depth=\{min_depth}",
    check=subject => deep_nesting_check(subject, min_depth),
  )
}

///|
fn deep_nesting_check(
  subject : @audit.Subject,
  min_depth : Int32,
) -> @audit.RuleReport {
  let graph = subject.graph()
  let findings = []
  for (function, key) in functions(graph) {
    let deep = own_test_depths(graph, function, key)
      .filter(p => p.1 >= min_depth)
      .map(p => p.0)
    if deep.length() > 0 {
      let name = key.name
      match
        try_finding(
          subject,
          deep.map(n => n.id),
          "\{deep.length()} tests nested >= \{min_depth} deep in \{name}",
          "nesting depth counts the test nodes between the body and the test",
        ) {
        Some(finding) => findings.push(finding)
        None => ()
      }
    }
  }
  @audit.RuleReport::complete(findings)
}

///|
/// D17, structural form: a function with at least `min_decisions` tests of
/// its own. A metric, not a flaw.
pub fn decision_density(
  min_decisions~ : Int32,
) -> @audit.Rule raise RuleArgError {
  guard min_decisions >= 1 else {
    raise InvalidThreshold(what="min_decisions", value=min_decisions)
  }
  @audit.Rule::new(
    id="structural/decision_density",
    version="1;min_decisions=\{min_decisions}",
    check=subject => decision_density_check(subject, min_decisions),
  )
}

///|
fn decision_density_check(
  subject : @audit.Subject,
  min_decisions : Int32,
) -> @audit.RuleReport {
  let graph = subject.graph()
  let findings = []
  for (function, key) in functions(graph) {
    let tests = own_tests(subject.index(), function, key)
    if tests.length() >= min_decisions {
      let name = key.name
      match
        try_finding(
          subject,
          tests.map(n => n.id),
          "\{name} makes \{tests.length()} decisions",
          "counts the function's own tests, not expanded callees",
        ) {
        Some(finding) => findings.push(finding)
        None => ()
      }
    }
  }
  @audit.RuleReport::complete(findings)
}

///|
/// D6, structural form: an `if` whose then and else branches have the same
/// projected ordered-forest shape. Projected shape, not body equivalence.
pub fn similar_branch_shape() -> @audit.Rule {
  @audit.Rule::new(
    id="structural/similar_branch_shape",
    version="2",
    check=similar_branch_check,
  )
}

///|
fn similar_branch_check(subject : @audit.Subject) -> @audit.RuleReport {
  let graph = subject.graph()
  let findings = []
  for (function, key) in functions(graph) {
    for node in subject.index().subtree(function.id) {
      if node.site.function == key && node.kind() is If(..) {
        let then_shape = forest_shape(graph, node, Then)
        let else_shape = forest_shape(graph, node, Else)
        if then_shape.length() > 0 && then_shape == else_shape {
          match
            try_finding(
              subject,
              [node.id],
              "the branches of an if have the same shape",
              "then and else project to the same ordered forest; shape is not semantic equivalence",
            ) {
            Some(finding) => findings.push(finding)
            None => ()
          }
        }
      }
    }
  }
  @audit.RuleReport::complete(findings)
}

///|
/// D15, structural form: two loops of one function whose bodies have the
/// same projected ordered-forest shape. Projected shape, not body
/// equivalence.
pub fn similar_loop_shape() -> @audit.Rule {
  @audit.Rule::new(
    id="structural/similar_loop_shape",
    version="2",
    check=similar_loop_check,
  )
}

///|
fn similar_loop_check(subject : @audit.Subject) -> @audit.RuleReport {
  let graph = subject.graph()
  let findings = []
  for (function, key) in functions(graph) {
    let by_shape : Map[Array[ShapeToken], Array[@graph.NodeId]] = Map([])
    for node in subject.index().subtree(function.id) {
      if node.site.function == key &&
        (
          node.kind() is While(..) ||
          node.kind() is For(..) ||
          node.kind() is ForIn(..)
        ) {
        let shape = forest_shape(graph, node, Body)
        if shape.length() == 0 {
          continue
        }
        match by_shape.get(shape) {
          Some(arr) => arr.push(node.id)
          None => by_shape[shape] = [node.id]
        }
      }
    }
    for _, anchors in by_shape {
      if anchors.length() >= 2 {
        match
          try_finding(
            subject,
            anchors,
            "\{anchors.length()} loops share a body shape",
            "the loop bodies project to the same ordered forest; shape is not semantic equivalence",
          ) {
          Some(finding) => findings.push(finding)
          None => ()
        }
      }
    }
  }
  @audit.RuleReport::complete(findings)
}
