// Rule algebra tests. Expected ids, ordinals, sites and findings are
// written by hand from the sample graph and the rule definitions.

///|
fn span(line : Int32) -> @source.Span {
  { file: "a.mbt", start_line: line, start_col: 1, end_line: line, end_col: 9, }
}

///|
/// f: guard x != 0 else { panic() }; if x > 0 { return 1 } else { return 0 }
fn sample() -> @graph.Graph raise @graph.GraphError {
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
  let guard_node = b.add(root, Body, Guard(cond="x != 0"), span(2))
  ignore(b.add(guard_node, Else, Panic, span(2)))
  let if_node = b.add(root, Body, If(cond="x > 0"), span(3))
  ignore(b.add(if_node, Then, Return(value=Some("1")), span(3)))
  ignore(b.add(if_node, Else, Return(value=Some("0")), span(3)))
  b.finish()
}

///|
fn subject(graph : @graph.Graph) -> @audit.Subject {
  let producer : @graph.Producer = {
    name: "rille",
    version: "0.0.2",
    commit: Known("abc"),
    module_commit: Known("def"),
  }
  @audit.Subject::new(graph, producer)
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
/// f: if <cond> { return 1 } else { return 0 }, built from the same root
/// key and edge paths so the if node keeps the same NodeId across graphs.
fn graph_with_cond(
  cond : String,
  line : Int32,
) -> @graph.Graph raise @graph.GraphError {
  let f = @graph.FnKey::new("m", "f")
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(line),
  )
  let if_node = b.add(root, Body, If(cond~), span(line))
  ignore(b.add(if_node, Then, Return(value=Some("1")), span(line)))
  ignore(b.add(if_node, Else, Return(value=Some("0")), span(line)))
  b.finish()
}

///|
/// The id and ordinal of every execution of a run, in order.
fn run_ids(ruleset : @audit.RuleSet, subject : @audit.Subject) -> String {
  ruleset.run(subject).reports().map(r => "\{r.ordinal()}:\{r.id()}").join(" ")
}

///|
/// A custom rule: one finding anchored at every `if` node.
fn if_nodes_rule(subject : @audit.Subject) -> @audit.RuleReport {
  let anchors = subject
    .graph()
    .nodes()
    .filter(n => n.kind() is If(..))
    .map(n => n.id)
    .collect()
  if anchors.length() == 0 {
    return @audit.RuleReport::complete([])
  }
  let finding = @audit.Finding::new(
    subject,
    anchors~,
    summary="if nodes",
    evidence="every If node",
  ) catch {
    EmptyAnchors => return @audit.RuleReport::skipped(["no anchors"])
    InvalidAnchor => return @audit.RuleReport::skipped(["foreign anchor"])
  }
  @audit.RuleReport::complete([finding])
}

///|
/// A custom rule: one finding anchored at every test node.
fn tests_rule(subject : @audit.Subject) -> @audit.RuleReport {
  let anchors = subject.graph().tests().map(n => n.id).collect()
  if anchors.length() == 0 {
    return @audit.RuleReport::complete([])
  }
  let finding = @audit.Finding::new(
    subject,
    anchors~,
    summary="tests",
    evidence="every test",
  ) catch {
    _ => return @audit.RuleReport::skipped(["bad anchors"])
  }
  @audit.RuleReport::complete([finding])
}

///|
// oracle: A (hand-written ids of a three-rule run)
test "combine is associative and empty is the unit" {
  let s = subject(sample())
  let rule = (id : String) => {
    @audit.Rule::new(id~, version="1", check=_ => {
      @audit.RuleReport::complete([])
    })
  }
  let a = @audit.RuleSet::singleton(rule("a"))
  let b = @audit.RuleSet::singleton(rule("b"))
  let c = @audit.RuleSet::singleton(rule("c"))
  let left = a.combine(b).combine(c)
  let right = a.combine(b.combine(c))
  assert_eq(run_ids(left, s), run_ids(right, s))
  inspect(run_ids(left, s), content="1:a 2:b 3:c")
  assert_eq(run_ids(a.combine(@audit.RuleSet::empty()), s), "1:a")
  assert_eq(run_ids(@audit.RuleSet::empty().combine(a), s), "1:a")
  assert_eq(run_ids(@audit.RuleSet::empty(), s), "")
}

///|
// oracle: A (a duplicate rule runs once per occurrence, in order)
test "duplicate rules are preserved, not deduplicated" {
  let s = subject(sample())
  let r = @audit.Rule::new(id="dup", version="1", check=_ => {
    @audit.RuleReport::complete([])
  })
  let set = @audit.RuleSet::singleton(r).combine(@audit.RuleSet::singleton(r))
  inspect(run_ids(set, s), content="1:dup 2:dup")
}

///|
// oracle: A (hand-written statuses and diagnostics)
test "report constructors cover complete, partial and skipped" {
  let s = subject(sample())
  let anchor = s.graph().root().id
  let finding = @audit.Finding::new(
    s,
    anchors=[anchor],
    summary="root",
    evidence="the root",
  )
  let complete = @audit.RuleReport::complete([finding])
  assert_true(complete.status() is Complete)
  assert_eq(complete.findings().count(), 1)
  assert_eq(complete.diagnostics().count(), 0)
  let partial = @audit.RuleReport::partial([], ["half"])
  assert_true(partial.status() is Partial)
  assert_eq(partial.findings().count(), 0)
  assert_eq(partial.diagnostics().collect(), ["half"])
  let skipped = @audit.RuleReport::skipped(["nope"])
  assert_true(skipped.status() is Skipped)
  assert_eq(skipped.findings().count(), 0)
  assert_eq(skipped.diagnostics().collect(), ["nope"])
}

///|
/// The outcome of a finding: `ok`, `empty` or `invalid`.
fn finding_outcome(
  subject : @audit.Subject,
  anchors : Array[@graph.NodeId],
) -> String {
  let _finding = @audit.Finding::new(
    subject,
    anchors~,
    summary="x",
    evidence="x",
  ) catch {
    EmptyAnchors => return "empty"
    InvalidAnchor => return "invalid"
  }
  "ok"
}

///|
// oracle: A (hand-written anchors: empty, a foreign id, a valid id)
test "Finding::new rejects empty and foreign anchors" {
  let graph = sample()
  let s = subject(graph)
  let tiny_f = @graph.FnKey::new("other", "f")
  let (tiny, tiny_root) = @graph.GraphBuilder::new(
    module_name="other",
    package_path="other",
    entry="f",
    depth=0,
    target="native",
    root=tiny_f,
    span=span(1),
  )
  ignore(tiny_root)
  let foreign = tiny.finish().root().id
  assert_eq(finding_outcome(s, []), "empty")
  assert_eq(finding_outcome(s, [foreign]), "invalid")
  assert_eq(finding_outcome(s, [graph.root().id]), "ok")
}

///|
// oracle: A (hand-written finding of the if-nodes rule)
test "a custom rule uses the checked factory" {
  let graph = sample()
  let s = subject(graph)
  let rule = @audit.Rule::new(id="if_nodes", version="1", check=subject => {
    if_nodes_rule(subject)
  })
  let report = @audit.RuleSet::singleton(rule)
    .run(s)
    .reports()
    .next()
    .unwrap()
    .report()
  assert_true(report.status() is Complete)
  let findings = report.findings().collect()
  assert_eq(findings.length(), 1)
  let if_node = graph.nodes().filter(n => n.kind() is If(..)).next().unwrap()
  assert_eq(findings[0].summary(), "if nodes")
  assert_eq(findings[0].occurrences().next().unwrap(), if_node.id)
  assert_eq(findings[0].sites().next().unwrap(), if_node.site)
}

///|
// oracle: A (hand-written sites of a finding with duplicate anchors)
test "a finding derives distinct sites, keeping given occurrences" {
  let graph = sample()
  let s = subject(graph)
  let if_node = graph.nodes().filter(n => n.kind() is If(..)).next().unwrap()
  let finding = @audit.Finding::new(
    s,
    anchors=[if_node.id, if_node.id],
    summary="dup",
    evidence="twice",
  )
  assert_eq(finding.occurrences().count(), 2)
  assert_eq(finding.sites().count(), 1)
  assert_eq(finding.sites().next().unwrap(), if_node.site)
  assert_eq(finding.evidence(), "twice")
}

///|
// oracle: A (hand-written ids and versions of two custom rules combined)
test "two custom rules combine and keep their own ids and versions" {
  let s = subject(sample())
  let set = @audit.RuleSet::singleton(
    @audit.Rule::new(id="if_nodes", version="1", check=subject => {
      if_nodes_rule(subject)
    }),
  ).combine(
    @audit.RuleSet::singleton(
      @audit.Rule::new(id="tests", version="2", check=subject => {
        tests_rule(subject)
      }),
    ),
  )
  inspect(
    set
    .run(s)
    .reports()
    .map(r => "\{r.ordinal()}:\{r.id()}/\{r.version()}")
    .join(" "),
    content="1:if_nodes/1 2:tests/2",
  )
}

///|
// oracle: A (the same root key and edge paths give the same NodeId, but
// different conditions give different graphs)
test "distinct graphs can share graph-local NodeIds" {
  let g1 = graph_with_cond("x > 0", 1)
  let g2 = graph_with_cond("y > 0", 1)
  let if1 = g1.tests().next().unwrap()
  let if2 = g2.tests().next().unwrap()
  assert_eq(if1.id, if2.id)
  assert_true(if1.kind() != if2.kind())
}

///|
// oracle: A (a finding made for one subject is foreign to another, so the
// report becomes Partial with a diagnostic, never silently Complete)
test "a foreign finding is diagnosed, not silently dropped" {
  let g1 = graph_with_cond("x > 0", 1)
  let g2 = graph_with_cond("y > 0", 1)
  let subject1 = subject(g1)
  let subject2 = subject(g2)
  let anchor = g1.root().id
  let foreign = @audit.Finding::new(
    subject1,
    anchors=[anchor],
    summary="s",
    evidence="e",
  )
  let rule = @audit.Rule::new(id="foreign", version="1", check=_ => {
    @audit.RuleReport::complete([foreign])
  })
  let report = @audit.RuleSet::singleton(rule)
    .run(subject2)
    .reports()
    .next()
    .unwrap()
    .report()
  assert_true(report.status() is Partial)
  assert_eq(report.findings().count(), 0)
  assert_eq(report.diagnostics().collect(), [
    "finding belongs to a different graph snapshot",
  ])
}

///|
// oracle: A (pairing a RunReport with a different graph is rejected in the
// batch document)
test "a RunReport paired with the wrong graph is rejected" {
  let g1 = graph_with_cond("x > 0", 1)
  let g2 = graph_with_cond("y > 0", 1)
  let subject1 = subject(g1)
  let subject2 = subject(g2)
  let rule = @audit.Rule::new(id="empty", version="1", check=_ => {
    @audit.RuleReport::complete([])
  })
  let report = @audit.RuleSet::singleton(rule).run(subject1)
  let entry = @audit.BatchEntry::new(package_path="", entry="f", depth=0)
  let audit = @audit.EntryAudit::new(
    entry~,
    outcome=@audit.EntryOutcome::Run(subject2, report),
  )
  let batch = @audit.AuditBatch::new(
    producer=producer(),
    provenance=@audit.SourceProvenance::new(
      Known("def"),
      Unverified(reason="unchecked"),
    ),
    module_name="m",
    target="native",
    entries=[audit],
  )
  json_inspect(batch.to_json(), content={
    "schema": "rille.audit/1",
    "producer": {
      "name": "rille",
      "version": "0.0.2",
      "commit": "abc",
      "module_commit": "def",
    },
    "source_provenance": {
      "head": { "commit": "def" },
      "worktree": { "kind": "unverified", "reason": "unchecked" },
    },
    "module": "m",
    "target": "native",
    "entries": [
      {
        "package": "",
        "entry": "f",
        "depth": 0,
        "result": "error",
        "error": "report does not belong to this graph snapshot",
      },
    ],
  })
}

///|
/// f: call g with an `Ambiguous(name="f", definitions=[(key, span)])`
/// resolution, where `key` is supplied by the caller.
fn ambiguous_graph(key : @graph.FnKey) -> @graph.Graph raise @graph.GraphError {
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
  let defs : Array[(@graph.FnKey, @source.Span)] = [(key, span(2))]
  ignore(
    b.add(
      root,
      Body,
      Call(
        callee="g",
        resolution=Unresolved(Ambiguous(name="f", definitions=defs)),
        target=Known,
      ),
      span(2),
    ),
  )
  b.finish()
}

///|
// oracle: A (FnKey textual encodings collide, so rille.graph/1 loses the
// difference, but the typed snapshot identity keeps it)
test "lossy documents are distinguished by snapshot identity" {
  let key1 = @graph.FnKey::new("a::b", "c")
  let key2 = @graph.FnKey::new("a", "b::c")
  assert_true(key1 != key2)
  assert_eq(key1.to_string(), key2.to_string())
  let g1 = ambiguous_graph(key1)
  let g2 = ambiguous_graph(key2)
  assert_eq(
    g1.document(producer()).stringify(),
    g2.document(producer()).stringify(),
  )
  let subject1 = @audit.Subject::new(g1, producer())
  let subject2 = @audit.Subject::new(g2, producer())
  let finding = @audit.Finding::new(
    subject1,
    anchors=[g1.root().id],
    summary="s",
    evidence="e",
  )
  let rule = @audit.Rule::new(id="foreign", version="1", check=_ => {
    @audit.RuleReport::complete([finding])
  })
  let report = @audit.RuleSet::singleton(rule)
    .run(subject2)
    .reports()
    .next()
    .unwrap()
    .report()
  assert_true(report.status() is Partial)
}

///|
// oracle: A (a valid report attached to incompatible batch metadata is
// rejected with a named mismatch)
test "incompatible batch metadata is rejected" {
  let graph = graph_with_cond("x > 0", 1)
  let subject1 = subject(graph)
  let rule = @audit.Rule::new(id="empty", version="1", check=_ => {
    @audit.RuleReport::complete([])
  })
  let report = @audit.RuleSet::singleton(rule).run(subject1)
  let entry = @audit.BatchEntry::new(package_path="", entry="f", depth=0)
  let audit = @audit.EntryAudit::new(
    entry~,
    outcome=@audit.EntryOutcome::Run(subject1, report),
  )
  let batch = @audit.AuditBatch::new(
    producer=producer(),
    provenance=@audit.SourceProvenance::new(
      Known("def"),
      Unverified(reason="unchecked"),
    ),
    module_name="m",
    target="js",
    entries=[audit],
  )
  json_inspect(batch.to_json(), content={
    "schema": "rille.audit/1",
    "producer": {
      "name": "rille",
      "version": "0.0.2",
      "commit": "abc",
      "module_commit": "def",
    },
    "source_provenance": {
      "head": { "commit": "def" },
      "worktree": { "kind": "unverified", "reason": "unchecked" },
    },
    "module": "m",
    "target": "js",
    "entries": [
      {
        "package": "",
        "entry": "f",
        "depth": 0,
        "result": "error",
        "error": "target does not match the batch",
      },
    ],
  })
}

///|
// oracle: A (GraphBuilder::finish owns the resolution arrays, so mutating
// the caller's array does not change the graph)
test "mutating the original resolution array does not change the graph" {
  let f = @graph.FnKey::new("m", "f")
  let key = @graph.FnKey::new("m", "g")
  let defs : Array[(@graph.FnKey, @source.Span)] = [(key, span(2))]
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m",
    entry="f",
    depth=0,
    target="native",
    root=f,
    span=span(1),
  )
  let call = b.add(
    root,
    Body,
    Call(
      callee="g",
      resolution=Unresolved(Ambiguous(name="f", definitions=defs)),
      target=Known,
    ),
    span(2),
  )
  let graph = b.finish()
  defs.push((@graph.FnKey::new("m", "h"), span(3)))
  match graph.node(call).unwrap().kind() {
    Call(resolution=Unresolved(Ambiguous(definitions=d, ..)), ..) =>
      assert_eq(d.length(), 1)
    _ => fail("expected an ambiguous call")
  }
}

///|
// oracle: A (the subject snapshot owns its resolution arrays, so mutating a
// graph accessor payload does not change the snapshot)
test "mutating a graph accessor payload does not change the snapshot" {
  let graph = ambiguous_graph(@graph.FnKey::new("a::b", "c"))
  let subject1 = @audit.Subject::new(graph, producer())
  for node in graph.nodes() {
    match node.kind() {
      Call(resolution=Unresolved(Ambiguous(definitions=d, ..)), ..) =>
        d.push((@graph.FnKey::new("x", "y"), span(9)))
      _ => ()
    }
  }
  let fresh = ambiguous_graph(@graph.FnKey::new("a::b", "c"))
  let subject2 = @audit.Subject::new(fresh, producer())
  let finding = @audit.Finding::new(
    subject1,
    anchors=[fresh.root().id],
    summary="s",
    evidence="e",
  )
  let rule = @audit.Rule::new(id="ok", version="1", check=_ => {
    @audit.RuleReport::complete([finding])
  })
  let report = @audit.RuleSet::singleton(rule)
    .run(subject2)
    .reports()
    .next()
    .unwrap()
    .report()
  assert_true(report.status() is Complete)
}

///|
/// f: call m with an `UntypedReceiver(method_name="m", candidates)`
/// resolution.
fn untyped_graph(
  candidates : Array[@graph.FnKey],
) -> @graph.Graph raise @graph.GraphError {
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
  ignore(
    b.add(
      root,
      Body,
      Call(
        callee="m",
        resolution=Unresolved(UntypedReceiver(method_name="m", candidates~)),
        target=Known,
      ),
      span(2),
    ),
  )
  b.finish()
}

///|
/// Attempts to mutate an ambiguous call's definitions through a defensive
/// copy; the graph must be unaffected.
fn mutate_ambiguous(node : @graph.Node) -> Unit {
  match node.kind() {
    Call(resolution=Unresolved(Ambiguous(definitions=d, ..)), ..) =>
      d.push((@graph.FnKey::new("x", "y"), span(9)))
    _ => ()
  }
}

///|
// oracle: A (Node::kind returns a defensive copy, so mutating it never
// changes the graph)
test "graph accessor cannot mutate the graph" {
  let graph = ambiguous_graph(@graph.FnKey::new("a::b", "c"))
  let before = graph.document(producer()).stringify()
  for node in graph.nodes() {
    mutate_ambiguous(node)
  }
  let after = graph.document(producer()).stringify()
  assert_eq(before, after)
  // Exact structural equality, not only JSON equality: a subject over the
  // graph still matches a subject over a freshly built, identical graph.
  let subject = @audit.Subject::new(graph, producer())
  let fresh_subject = @audit.Subject::new(
    ambiguous_graph(@graph.FnKey::new("a::b", "c")),
    producer(),
  )
  let finding = @audit.Finding::new(
    subject,
    anchors=[graph.root().id],
    summary="s",
    evidence="e",
  )
  let rule = @audit.Rule::new(id="ok", version="1", check=_ => {
    @audit.RuleReport::complete([finding])
  })
  assert_true(
    @audit.RuleSet::singleton(rule)
    .run(fresh_subject)
    .reports()
    .next()
    .unwrap()
    .report()
    .status()
    is Complete,
  )
}

///|
// oracle: A (the candidates array is also a defensive copy)
test "untouched candidate arrays cannot mutate the graph" {
  let graph = untyped_graph([@graph.FnKey::new("m", "a")])
  let before = graph.document(producer()).stringify()
  for node in graph.nodes() {
    match node.kind() {
      Call(resolution=Unresolved(UntypedReceiver(candidates=c, ..)), ..) =>
        c.push(@graph.FnKey::new("m", "b"))
      _ => ()
    }
  }
  assert_eq(before, graph.document(producer()).stringify())
}

///|
// oracle: A (every public accessor yields defensive copies, so the graph
// never changes through any of them)
test "every public accessor returns a defensive copy" {
  let graph = ambiguous_graph(@graph.FnKey::new("a::b", "c"))
  let index = @query.GraphIndex::new(graph)
  let subject = @audit.Subject::new(graph, producer())
  let before = graph.document(producer()).stringify()
  let call_node = graph.children(graph.root()).collect()[0].1
  for node in graph.nodes() {
    mutate_ambiguous(node)
  }
  match graph.node(call_node.id) {
    Some(n) => mutate_ambiguous(n)
    None => ()
  }
  for child in graph.children(graph.root()) {
    mutate_ambiguous(child.1)
  }
  for node in index.occurrences(call_node.site) {
    mutate_ambiguous(node)
  }
  match index.parent(call_node.id) {
    Some(n) => mutate_ambiguous(n)
    None => ()
  }
  for node in index.subtree(call_node.id) {
    mutate_ambiguous(node)
  }
  for node in subject.graph().nodes() {
    mutate_ambiguous(node)
  }
  assert_eq(before, graph.document(producer()).stringify())
}
