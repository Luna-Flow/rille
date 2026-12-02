// Renderings of a graph: an indented text tree, the list of tests, Mermaid
// and Graphviz DOT. Each is a pure function of the graph to a `String`.

///|
/// The width at which renderers cut a text by default.
pub let default_width : Int32 = 80

///|
/// How a renderer cuts source texts. The JSON form never cuts.
#derive(Eq, Debug)
pub(all) enum Cut {
  /// Cut after this many characters, with `...`.
  Width(Int32)
  /// Keep every text whole.
  Full
}

///|
/// Source text on one line: runs of white space become one space, and the
/// text is cut as `cut` says.
fn one_line(text : String, cut : Cut) -> String {
  let buf = StringBuilder()
  let mut pending_space = false
  let mut count = 0
  for c in text {
    if c == ' ' || c == '\n' || c == '\t' || c == '\r' {
      pending_space = count > 0
      continue
    }
    if cut is Width(limit) && count >= limit {
      buf.write_string("...")
      return buf.to_string()
    }
    if pending_space {
      buf.write_char(' ')
      count += 1
      pending_space = false
    }
    buf.write_char(c)
    count += 1
  }
  buf.to_string()
}

///|
/// The producer's summary as a comment line in a format whose comments
/// start with `prefix`; empty without a producer.
fn header(
  graph : @graph.Graph,
  producer : @graph.Producer?,
  prefix : String,
) -> String {
  match producer {
    Some(p) => "\{prefix} \{p.summary(graph)}\n"
    None => ""
  }
}

///|
/// The test numbers `T1`, `T2`, ... of the tests, in pre-order.
fn test_numbers(graph : @graph.Graph) -> Map[@graph.NodeId, Int32] {
  let numbers = Map([])
  for node in graph.tests() {
    numbers[node.id] = numbers.length() + 1
  }
  numbers
}

///|
/// The text of a node's kind: condition, pattern, callee, value.
fn kind_text(kind : @graph.NodeKind, cut : Cut) -> String {
  match kind {
    Function(key) => key.name
    If(cond~) | Guard(cond~) | ArmGuard(cond~) | While(cond~) =>
      one_line(cond, cut)
    Match(scrutinee~) => one_line(scrutinee, cut)
    Arm(pattern~) => one_line(pattern, cut)
    For(cond~) =>
      match cond {
        Some(c) => one_line(c, cut)
        None => ""
      }
    ForIn(binders~, iterable~) =>
      "\{one_line(binders, cut)} in \{one_line(iterable, cut)}"
    Return(value~) =>
      match value {
        Some(v) => one_line(v, cut)
        None => ""
      }
    Raise(value~) => one_line(value, cut)
    Abort(args~) => one_line(args, cut)
    Call(callee~, ..) => one_line(callee, cut)
    Closure(text~) => one_line(text, cut)
    Try | Panic => ""
  }
}

///|
/// What became of a call, in words; empty for other kinds.
fn call_note(kind : @graph.NodeKind) -> String {
  guard kind is Call(resolution~, target~, ..) else { return "" }
  let note = match resolution {
    Expanded(key) => "-> \{key}"
    BackEdge(key) => "back edge to \{key}"
    DepthLimit(key) => "not followed (depth): \{key}"
    Local(name~) => "local \{name}"
    Unresolved(reason) => "unresolved: \{reason.message()}"
  }
  match target {
    Known => note
    Unknown(file~) => "\{note} [target condition of \{file} unknown]"
  }
}

///|
/// The label of a node: test number, kind name, text.
fn label(
  node : @graph.Node,
  numbers : Map[@graph.NodeId, Int32],
  cut : Cut,
) -> String {
  let number = match numbers.get(node.id) {
    Some(n) => "T\{n} "
    None => ""
  }
  let text = kind_text(node.kind(), cut)
  if text == "" {
    "\{number}\{node.kind().name()}"
  } else {
    "\{number}\{node.kind().name()} \{text}"
  }
}

///|
/// The graph as an indented text tree, one node per line. Tests are
/// numbered `T1`, `T2`, ... in the order the flow meets them; a child is
/// prefixed by the kind of its edge unless that is `body`; calls say what
/// became of them; each line ends with the node's line, and a function's
/// line with its `file:line:col`. With a producer, the first line is
/// `# ` and the producer's summary.
pub fn text_tree(
  graph : @graph.Graph,
  producer? : @graph.Producer,
  cut~ : Cut = Width(default_width),
) -> String {
  let numbers = test_numbers(graph)
  let buf = StringBuilder()
  buf.write_string(header(graph, producer, "#"))
  fn visit(node : @graph.Node, edge : @graph.EdgeKind?, depth : Int32) -> Unit {
    buf.write_string(" ".repeat(depth * 2))
    match edge {
      Some(Body) | None => ()
      Some(e) => buf.write_string("\{e.name()}: ")
    }
    buf.write_string(label(node, numbers, cut))
    let note = call_note(node.kind())
    if note != "" {
      buf.write_string("  \{note}")
    }
    match node.kind() {
      Function(_) => buf.write_string("  [\{node.span.start_text()}]\n")
      _ => buf.write_string("  :\{node.span.start_line}\n")
    }
    for child in graph.children(node) {
      visit(child.1, Some(child.0), depth + 1)
    }
  }
  visit(graph.root(), None, 0)
  buf.to_string()
}

///|
/// The tests only, one per line in order, tab-separated: number, kind,
/// `file:line`, text, and the function the test is in. This is the list a
/// hand-drawn table of tests gives. With a producer, the first line is `# `
/// and the producer's summary.
pub fn test_list(
  graph : @graph.Graph,
  producer? : @graph.Producer,
  cut~ : Cut = Width(default_width),
) -> String {
  test_list_view(graph, producer?, cut~)
}

///|
/// The child of a call node under its `call` edge: the function body of its
/// expansion.
fn call_body_id(node : @graph.Node) -> @graph.NodeId? {
  for edge in node.edges() {
    if edge.kind is Call {
      return Some(edge.to)
    }
  }
  None
}

///|
/// `T3` for one test, `T3-T7` for a range.
fn test_range_text(first : Int32, last : Int32) -> String {
  if first == last {
    "T\{first}"
  } else {
    "T\{first}-T\{last}"
  }
}

///|
/// A numbered test row: its number in the complete graph, its node, and its
/// owning function — the site's function, never the caller of an expanded
/// occurrence.
priv struct TestRow {
  number : Int32
  node : @graph.Node
  owner : @graph.FnKey
}

///|
/// The tests of the complete graph, numbered 1.. in pre-order, with their
/// owning functions.
fn collect_test_rows(graph : @graph.Graph) -> Array[TestRow] {
  let rows : Array[TestRow] = []
  for node in graph.tests() {
    rows.push({ number: rows.length() + 1, node, owner: node.site.function, })
  }
  rows
}

///|
/// One line of a test: number, kind, `file:line`, text, function.
fn test_row_text(
  number : Int32,
  node : @graph.Node,
  owner : String,
  cut : Cut,
) -> String {
  "T\{number}\t\{node.kind().name()}\t\{node.span.file}:\{node.span.start_line}\t\{kind_text(node.kind(), cut)}\t\{owner}\n"
}

///|
/// The test numbers inside an expanded call's callee subtree, as a
/// contiguous `first..last` range; empty when it has no tests.
fn expansion_test_range(
  index : @query.GraphIndex,
  numbers : Map[@graph.NodeId, Int32],
  call : @graph.Node,
) -> (Int32, Int32)? {
  match call_body_id(call) {
    Some(body) => {
      let mut first : Int32? = None
      let mut last : Int32? = None
      for node in index.subtree(body) {
        if node.kind().is_test() {
          match numbers.get(node.id) {
            Some(n) => {
              if first is None {
                first = Some(n)
              }
              last = Some(n)
            }
            None => ()
          }
        }
      }
      match (first, last) {
        (Some(f), Some(l)) => Some((f, l))
        _ => None
      }
    }
    None => None
  }
}

///|
/// Whether every number in `first..last` has been directly rendered.
fn range_all_rendered(
  first : Int32,
  last : Int32,
  rendered : Map[Int32, Unit],
) -> Bool {
  let mut ok = true
  for n = first; n <= last; n = n + 1 {
    if !rendered.contains(n) {
      ok = false
      break
    }
  }
  ok
}

///|
/// `test_list` with presentation options, in four stages: numbering over the
/// complete graph, a visibility projection from each test's owning function,
/// a conservative folding of repeated expansions, then text rendering.
/// Hidden counts are computed from the owning function, independently of
/// folding, and numbers stay the numbers of the complete graph.
///
/// Folding is conservative: an expansion is folded only when its tests are
/// all visible and its representative's test numbers have actually been
/// rendered, so a reference never names a hidden or unmaterialized number.
/// `GraphIndex` is built only when folding is enabled. The graph and
/// `rille.graph/1` never change.
pub fn test_list_view(
  graph : @graph.Graph,
  producer? : @graph.Producer,
  cut~ : Cut = Width(default_width),
  fold~ : Bool = false,
  hide~ : Array[String] = [],
) -> String {
  let rows = collect_test_rows(graph)
  let hidden : Map[String, Unit] = Map::from_array(hide.map(name => (name, ())))
  let numbers : Map[@graph.NodeId, Int32] = Map([])
  for row in rows {
    numbers[row.node.id] = row.number
  }

  // Hidden statistics, from the owning function, independent of folding.
  let hidden_seen : Map[String, Unit] = Map([])
  let hidden_order : Array[String] = []
  let mut hidden_count = 0
  for row in rows {
    if hidden.contains(row.owner.name) {
      hidden_count += 1
      if !hidden_seen.contains(row.owner.name) {
        hidden_seen[row.owner.name] = ()
        hidden_order.push(row.owner.name)
      }
    }
  }

  let buf = StringBuilder()
  buf.write_string(header(graph, producer, "#"))

  if !fold {
    // No folding: emit every visible test, without building a GraphIndex.
    for row in rows {
      if !hidden.contains(row.owner.name) {
        buf.write_string(
          test_row_text(row.number, row.node, row.owner.name, cut),
        )
      }
    }
  } else {
    // Folding: build the index, plan conservative folds and render in
    // pre-order, interleaving test rows and reference rows.
    let index = @query.GraphIndex::new(graph)
    let fold_rep : Map[@graph.NodeId, @graph.NodeId] = Map([])
    for group in index.same_expansions() {
      let representative = group.representative()
      for other in group.members() {
        if other != representative {
          fold_rep[other] = representative
        }
      }
    }
    let rendered : Map[Int32, Unit] = Map([])
    fn visit(node : @graph.Node) -> Unit {
      match fold_rep.get(node.id) {
        Some(representative) => {
          let callee = match node.kind() {
            Call(resolution=Expanded(key), ..) => key.name
            _ => ""
          }
          let rep_node = graph.node(representative).unwrap()
          match
            (
              expansion_test_range(index, numbers, node),
              expansion_test_range(index, numbers, rep_node),
            ) {
            (Some((member_first, member_last)), Some((rep_first, rep_last))) =>
              if !hidden.contains(callee) &&
                range_all_rendered(rep_first, rep_last, rendered) {
                buf.write_string(
                  "\{test_range_text(member_first, member_last)}\tsame as \{test_range_text(rep_first, rep_last)}\t\{callee}\tcall at \{node.span.file}:\{node.span.start_line}\n",
                )
                return
              }
            _ => ()
          }
        }
        None => ()
      }
      match numbers.get(node.id) {
        Some(n) => {
          let owner = node.site.function.name
          if !hidden.contains(owner) {
            buf.write_string(test_row_text(n, node, owner, cut))
            rendered[n] = ()
          }
        }
        None => ()
      }
      for child in graph.children(node) {
        visit(child.1)
      }
    }
    visit(graph.root())
  }

  if hidden_count > 0 {
    hidden_order.sort()
    buf.write_string(
      "hidden: \{hidden_count} tests in \{hidden_order.join(", ")} (--hide)\n",
    )
  }
  buf.to_string()
}

///|
/// Names `n0`, `n1`, ... of the nodes in pre-order.
fn short_names(graph : @graph.Graph) -> Map[@graph.NodeId, String] {
  let names = Map([])
  for node in graph.nodes() {
    names[node.id] = "n\{names.length()}"
  }
  names
}

///|
fn mermaid_escape(text : String) -> String {
  let buf = StringBuilder()
  for c in text {
    match c {
      '"' => buf.write_string("#quot;")
      '<' => buf.write_string("#lt;")
      '>' => buf.write_string("#gt;")
      '#' => buf.write_string("#35;")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// The graph as a Mermaid flowchart. Nodes are named `n0`, `n1`, ... in
/// pre-order; tests are rhombi, exits stadiums, function bodies rounded
/// boxes, everything else boxes; each label ends with the node's line. With
/// a producer, the first line is the comment `%% ` and its summary.
pub fn mermaid(
  graph : @graph.Graph,
  producer? : @graph.Producer,
  cut~ : Cut = Width(default_width),
) -> String {
  let numbers = test_numbers(graph)
  let names = short_names(graph)
  let buf = StringBuilder()
  buf.write_string(header(graph, producer, "%%"))
  buf.write_string("flowchart TD\n")
  for node in graph.nodes() {
    let name = names.get(node.id).unwrap_or("")
    let text = mermaid_escape(
      "\{label(node, numbers, cut)} :\{node.span.start_line}",
    )
    let shaped = if node.kind().is_test() {
      "{\"\{text}\"}"
    } else if node.kind().is_exit() {
      "([\"\{text}\"])"
    } else if node.kind() is Function(_) {
      "(\"\{text}\")"
    } else {
      "[\"\{text}\"]"
    }
    buf.write_string("  \{name}\{shaped}\n")
  }
  for node in graph.nodes() {
    let from = names.get(node.id).unwrap_or("")
    for edge in node.edges() {
      let to = names.get(edge.to).unwrap_or("")
      buf.write_string("  \{from} -->|\{edge.kind.name()}| \{to}\n")
    }
  }
  buf.to_string()
}

///|
fn dot_escape(text : String) -> String {
  let buf = StringBuilder()
  for c in text {
    match c {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// The graph as Graphviz DOT. Nodes are named `n0`, `n1`, ... in pre-order;
/// tests are diamonds, exits ellipses, function bodies rounded boxes, and
/// unresolved calls dashed boxes; each label ends with the node's line. With
/// a producer, the first line is the comment `// ` and its summary.
pub fn dot(
  graph : @graph.Graph,
  producer? : @graph.Producer,
  cut~ : Cut = Width(default_width),
) -> String {
  let numbers = test_numbers(graph)
  let names = short_names(graph)
  let buf = StringBuilder()
  buf.write_string(header(graph, producer, "//"))
  buf.write_string(
    "digraph rille {\n  rankdir=TB;\n  node [shape=box, fontname=\"Helvetica\", fontsize=10];\n",
  )
  for node in graph.nodes() {
    let name = names.get(node.id).unwrap_or("")
    let text = dot_escape(
      "\{label(node, numbers, cut)}\n:\{node.span.start_line}",
    )
    let style = match node.kind() {
      If(..)
      | Guard(..)
      | Match(..)
      | ArmGuard(..)
      | While(..)
      | For(..)
      | ForIn(..)
      | Try => ", shape=diamond"
      Return(..) | Raise(..) | Abort(..) | Panic => ", shape=ellipse"
      Function(_) => ", style=rounded"
      Call(resolution=Unresolved(_), ..) => ", style=dashed"
      Arm(..) | Call(..) | Closure(..) => ""
    }
    buf.write_string("  \{name} [label=\"\{text}\"\{style}];\n")
  }
  for node in graph.nodes() {
    let from = names.get(node.id).unwrap_or("")
    for edge in node.edges() {
      let to = names.get(edge.to).unwrap_or("")
      buf.write_string("  \{from} -> \{to} [label=\"\{edge.kind.name()}\"];\n")
    }
  }
  buf.write_string("}\n")
  buf.to_string()
}
