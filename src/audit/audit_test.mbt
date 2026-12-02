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
    .filter(n => n.kind is If(..))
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
  let if_node = graph.nodes().filter(n => n.kind is If(..)).next().unwrap()
  assert_eq(findings[0].summary(), "if nodes")
  assert_eq(findings[0].occurrences().next().unwrap(), if_node.id)
  assert_eq(findings[0].sites().next().unwrap(), if_node.site)
}

///|
// oracle: A (hand-written sites of a finding with duplicate anchors)
test "a finding derives distinct sites, keeping given occurrences" {
  let graph = sample()
  let s = subject(graph)
  let if_node = graph.nodes().filter(n => n.kind is If(..)).next().unwrap()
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
