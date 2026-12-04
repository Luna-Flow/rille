// Exact site anchors: a finding's sites are built from its resolved
// occurrences, one per distinct (site, owning declaration). A bare site id
// cannot say which declaration it came from: an inherent method and a trait
// impl that print the same `T::f` give equal site ids for equal paths.
// Every expected value is written by hand from the fixture text.

///|
/// An inherent method and a trait impl printing `T::f`, with equal bodies,
/// and a caller. Declarations start at lines 5 (method), 8 (impl) and 11.
let anchor_source : String =
  #|struct T {}
  #|trait F {
  #|  f(Self, Bool) -> Int
  #|}
  #|fn T::f(self : T, alpha : Bool) -> Int {
  #|  if alpha { 1 } else { 0 }
  #|}
  #|impl F for T with f(self, alpha) {
  #|  if alpha { 1 } else { 0 }
  #|}
  #|fn caller(t : T, alpha : Bool) -> Int {
  #|  0
  #|}

///|
fn anchor_span(line : Int32) -> @source.Span {
  {
    file: "src/p/a.mbt",
    start_line: line,
    start_col: 1,
    end_line: line,
    end_col: 2,
  }
}

///|
/// A graph of `caller` in which one function expansion of each `T::f`
/// declaration holds an `if` at the same path, so the two `if` nodes have
/// equal site ids. Returns the graph and the two `if` nodes, method first.
fn anchor_graph() -> (@graph.Graph, @graph.NodeId, @graph.NodeId) raise {
  let key = @graph.FnKey::new("m/p", "T::f")
  let (builder, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m/p",
    entry="caller",
    depth=1,
    target="native",
    root=@graph.FnKey::new("m/p", "caller"),
    span=anchor_span(11),
  )
  let call_a = builder.add(
    root,
    Body,
    Call(callee="T::f", resolution=Expanded(key), target=Known),
    anchor_span(12),
  )
  let method_fn = builder.add(call_a, Call, Function(key), anchor_span(5))
  let if_a = builder.add(method_fn, Body, If(cond="alpha"), anchor_span(6))
  let call_b = builder.add(
    root,
    Body,
    Call(callee="T::f", resolution=Expanded(key), target=Known),
    anchor_span(12),
  )
  let impl_ = builder.add(call_b, Call, Function(key), anchor_span(8))
  let if_b = builder.add(impl_, Body, If(cond="alpha"), anchor_span(9))
  (builder.finish(), if_a, if_b)
}

///|
fn anchor_text(anchor : SiteAnchor) -> String {
  let owner = match anchor.declaration() {
    Some(id) => "\{id.kind().name()}@\{id.start_line()}"
    None => "unowned"
  }
  "\{anchor.site()} \{owner}"
}

///|
fn anchor_entry() -> EntryId {
  EntryId::new(
    declaration=@inventory.DeclarationId::new(
      package_path="p",
      file="src/p/a.mbt",
      kind=@inventory.DeclarationKind::Free,
      owner="",
      name="caller",
      start_line=11,
      start_col=1,
    ),
    depth=1,
  )
}

///|
test "two expansions with equal site ids give two exact sites" {
  let repository = exact_repository([exact_file("src/p/a.mbt", anchor_source)])
  let inventory = @inventory.Inventory::build(repository)
  let (graph, if_a, if_b) = anchor_graph()
  let node_a = graph.node(if_a).unwrap()
  let node_b = graph.node(if_b).unwrap()
  // The defect's precondition: the bare site ids are equal.
  assert_eq(node_a.site, node_b.site)
  let (resolved, missing) = resolve_occurrences(
    graph,
    enclosing_functions(graph),
    declaration_starts(inventory),
    repository,
    anchor_entry(),
    [if_a, if_b].iter(),
  )
  assert_eq(missing.length(), 0)
  let (anchors, unowned) = exact_site_anchors(resolved)
  inspect(
    anchors.map(anchor_text).join("\n"),
    content=(
      #|m/p::T::f#body0 method@5
      #|m/p::T::f#body0 impl@8
    ),
  )
  assert_eq(unowned.length(), 0)
  // The occurrence order does not change which exact sites there are.
  let (reversed, _) = exact_site_anchors(resolved.rev())
  inspect(
    reversed.map(anchor_text).join("\n"),
    content=(
      #|m/p::T::f#body0 impl@8
      #|m/p::T::f#body0 method@5
    ),
  )
  let left = anchors.map(anchor_text)
  left.sort()
  let right = reversed.map(anchor_text)
  right.sort()
  assert_eq(left, right)
  // Every occurrence's anchor is a site and every site has an occurrence.
  let finding : ScanFinding = {
    rule_id: "r",
    rule_version: "1",
    summary: "s",
    evidence: "",
    sites: anchors,
    occurrences: resolved,
  }
  assert_true(finding.sites_match_occurrences())
  // The projection this replaced kept one site id and the first owner, so
  // the impl's site was attributed to the method.
  let bare : Array[@graph.SiteId] = []
  for o in resolved {
    if !bare.contains(o.site()) {
      bare.push(o.site())
    }
  }
  assert_eq(bare.length(), 1)
  // A finding whose sites drop one owner fails the relation.
  let lossy : ScanFinding = { ..finding, sites: [anchors[0]], }
  assert_false(lossy.sites_match_occurrences())
}

///|
test "one declaration expanded twice is one exact site with two occurrences" {
  let repository = exact_repository([exact_file("src/p/a.mbt", anchor_source)])
  let inventory = @inventory.Inventory::build(repository)
  let key = @graph.FnKey::new("m/p", "T::f")
  let (builder, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m/p",
    entry="caller",
    depth=1,
    target="native",
    root=@graph.FnKey::new("m/p", "caller"),
    span=anchor_span(11),
  )
  let ifs : Array[@graph.NodeId] = []
  for _ in 0..<2 {
    let call = builder.add(
      root,
      Body,
      Call(callee="T::f", resolution=Expanded(key), target=Known),
      anchor_span(12),
    )
    let method_fn = builder.add(call, Call, Function(key), anchor_span(5))
    ifs.push(builder.add(method_fn, Body, If(cond="alpha"), anchor_span(6)))
  }
  let graph = builder.finish()
  let (resolved, _) = resolve_occurrences(
    graph,
    enclosing_functions(graph),
    declaration_starts(inventory),
    repository,
    anchor_entry(),
    ifs.iter(),
  )
  assert_eq(resolved.length(), 2)
  let (anchors, _) = exact_site_anchors(resolved)
  inspect(
    anchors.map(anchor_text).join("\n"),
    content="m/p::T::f#body0 method@5",
  )
}

///|
test "occurrences of unknown owner are reported, never given an owner" {
  // A function expansion that starts where no declaration starts has no
  // owner. Its occurrences keep `None`, and the site is listed as unowned so
  // the scan marks the entry partial.
  let repository = exact_repository([exact_file("src/p/a.mbt", anchor_source)])
  let inventory = @inventory.Inventory::build(repository)
  let key = @graph.FnKey::new("m/p", "T::f")
  let (builder, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m/p",
    entry="caller",
    depth=1,
    target="native",
    root=@graph.FnKey::new("m/p", "caller"),
    span=anchor_span(11),
  )
  let call = builder.add(
    root,
    Body,
    Call(callee="T::f", resolution=Expanded(key), target=Known),
    anchor_span(12),
  )
  let ghost = builder.add(call, Call, Function(key), anchor_span(2))
  let node = builder.add(ghost, Body, If(cond="alpha"), anchor_span(3))
  let graph = builder.finish()
  let (resolved, _) = resolve_occurrences(
    graph,
    enclosing_functions(graph),
    declaration_starts(inventory),
    repository,
    anchor_entry(),
    [node].iter(),
  )
  let (anchors, unowned) = exact_site_anchors(resolved)
  inspect(
    anchors.map(anchor_text).join("\n"),
    content="m/p::T::f#body0 unowned",
  )
  inspect(unowned.map(s => s.to_string()).join(","), content="m/p::T::f#body0")
}

///|
test "reachable scan: same-name declarations expanded below an impl" {
  // The impl (line 10) calls `T::check`, which resolves to the inherent
  // method (line 5) of the same display name. The method's repeated
  // condition is reached from its own entry and from the impl's expansion:
  // one candidate owned by the method. The impl's own repeated condition is
  // a second candidate owned by the impl. Neither is merged with the other.
  let source =
    #|struct T {}
    #|trait Check {
    #|  check(Self, Bool, Bool) -> Int
    #|}
    #|fn T::check(self : T, alpha : Bool, beta : Bool) -> Int {
    #|  if alpha && beta { return 1 }
    #|  if alpha && beta { return 2 }
    #|  0
    #|}
    #|impl Check for T with check(self, alpha, beta) {
    #|  if alpha && beta { return 3 }
    #|  if alpha && beta { return 4 }
    #|  T::check(self, alpha, beta)
    #|}
  let result = exact_scan(exact_repository([exact_file("src/p/a.mbt", source)]))
  let lines : Array[String] = []
  for finding in result.findings() {
    if finding.rule_id() != "structural/repeated_condition_text" {
      continue
    }
    assert_true(finding.sites_match_occurrences())
    let owners = finding
      .sites()
      .map(a => {
        match a.declaration() {
          Some(id) => "\{id.kind().name()}@\{id.start_line()}"
          None => "unowned"
        }
      })
      .collect()
    let from = finding
      .occurrences()
      .map(o => {
        "\{o.entry().declaration().kind().name()}:\{o.span().start_line}"
      })
      .collect()
    lines.push("\{owners.join(",")} from \{from.join(",")}")
  }
  inspect(
    lines.join("\n"),
    content=(
      #|method@5,method@5 from method:6,method:7,impl:6,impl:7
      #|impl@10,impl@10 from impl:11,impl:12
    ),
  )
  // The impl's graph expands the method instead of cutting it as recursion.
  let impl_entry = result
    .entries()
    .filter(e => e.declaration().id().kind() is TraitImpl)
    .collect()[0]
  let expanded = impl_entry
    .graph()
    .unwrap()
    .nodes()
    .filter_map(n => {
      match n.kind() {
        Call(resolution=Expanded(_), ..) => Some("expanded")
        Call(resolution=BackEdge(_), ..) => Some("back edge")
        _ => None
      }
    })
    .collect()
  inspect(expanded.join(","), content="expanded")
  for finding in result.findings() {
    assert_true(finding.sites_match_occurrences())
  }
}

///|
/// A graph of `caller` with two expansions of `T::f` that start where no
/// declaration starts (lines 2 and 3), each holding an `if` at the same path:
/// equal bare site ids, owner unknown for both. Returns the graph and the two
/// `if` nodes.
fn ghost_graph() -> (@graph.Graph, @graph.NodeId, @graph.NodeId) raise {
  let key = @graph.FnKey::new("m/p", "T::f")
  let (builder, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m/p",
    entry="caller",
    depth=1,
    target="native",
    root=@graph.FnKey::new("m/p", "caller"),
    span=anchor_span(11),
  )
  let ifs : Array[@graph.NodeId] = []
  for line in [2, 3] {
    let call = builder.add(
      root,
      Body,
      Call(callee="T::f", resolution=Expanded(key), target=Known),
      anchor_span(12),
    )
    let ghost = builder.add(call, Call, Function(key), anchor_span(line))
    ifs.push(builder.add(ghost, Body, If(cond="alpha"), anchor_span(line)))
  }
  (builder.finish(), ifs[0], ifs[1])
}

///|
fn ghost_text(anchor : SiteAnchor) -> String {
  let owner = match anchor.declaration() {
    Some(id) => "\{id.kind().name()}@\{id.start_line()}"
    None => "unowned"
  }
  let seen = match anchor.unresolved() {
    Some(o) => " at \{o.node()}"
    None => ""
  }
  "\{anchor.site()} \{owner}\{seen}"
}

///|
test "two unknown-owner expansions with equal site ids stay two sites" {
  let repository = exact_repository([exact_file("src/p/a.mbt", anchor_source)])
  let inventory = @inventory.Inventory::build(repository)
  let (graph, if_a, if_b) = ghost_graph()
  // The precondition: equal bare site ids, and no owner for either.
  assert_eq(graph.node(if_a).unwrap().site, graph.node(if_b).unwrap().site)
  let (resolved, _) = resolve_occurrences(
    graph,
    enclosing_functions(graph),
    declaration_starts(inventory),
    repository,
    anchor_entry(),
    [if_a, if_b].iter(),
  )
  assert_true(resolved.iter().all(o => o.declaration() is None))
  let (anchors, unowned) = exact_site_anchors(resolved)
  // Two anchors, each naming the occurrence it was seen at: the equal site
  // ids are not read as one site of one declaration.
  assert_eq(anchors.length(), 2)
  assert_true(anchors[0] != anchors[1])
  inspect(
    anchors.map(ghost_text).join("\n"),
    content=(
      #|m/p::T::f#body0 unowned at m/p::caller/body0/call0/body0
      #|m/p::T::f#body0 unowned at m/p::caller/body1/call0/body0
    ),
  )
  // The site is still reported once as of unknown owner, so the entry is
  // partial.
  inspect(unowned.map(s => s.to_string()).join(","), content="m/p::T::f#body0")
  let finding : ScanFinding = {
    rule_id: "r",
    rule_version: "1",
    summary: "s",
    evidence: "",
    sites: anchors,
    occurrences: resolved,
  }
  assert_true(finding.sites_match_occurrences())
  // Collapsing them to one anchor without an occurrence breaks the relation.
  let collapsed : ScanFinding = {
    ..finding,
    sites: [SiteAnchor::new(site=anchors[0].site(), declaration=None)],
  }
  assert_false(collapsed.sites_match_occurrences())
}

///|
test "unknown-owner findings of two entries are not merged by site id" {
  let repository = exact_repository([exact_file("src/p/a.mbt", anchor_source)])
  let inventory = @inventory.Inventory::build(repository)
  let other_entry = EntryId::new(
    declaration=@inventory.DeclarationId::new(
      package_path="p",
      file="src/p/a.mbt",
      kind=@inventory.DeclarationKind::Inherent,
      owner="T",
      name="f",
      start_line=5,
      start_col=1,
    ),
    depth=1,
  )
  let findings : Array[ScanFinding] = []
  let index : Map[FindingKey, Int32] = Map([])
  let (graph, if_a, _) = ghost_graph()
  for entry in [anchor_entry(), other_entry] {
    // The same graph under two entries: equal node, equal site id, owner
    // unknown in both.
    let (resolved, _) = resolve_occurrences(
      graph,
      enclosing_functions(graph),
      declaration_starts(inventory),
      repository,
      entry,
      [if_a].iter(),
    )
    let (anchors, _) = exact_site_anchors(resolved)
    for occurrence in resolved {
      merge_finding(findings, index, "r", "1", "s", "", anchors, occurrence)
    }
  }
  assert_eq(findings.length(), 2)
  for finding in findings {
    assert_eq(finding.occurrences.length(), 1)
    assert_true(finding.sites_match_occurrences())
  }
  // Owned findings of two entries at one exact site are still one finding.
  let (owned_graph, owned_if, _) = anchor_graph()
  let owned : Array[ScanFinding] = []
  let owned_index : Map[FindingKey, Int32] = Map([])
  for entry in [anchor_entry(), other_entry] {
    let (resolved, _) = resolve_occurrences(
      owned_graph,
      enclosing_functions(owned_graph),
      declaration_starts(inventory),
      repository,
      entry,
      [owned_if].iter(),
    )
    let (anchors, _) = exact_site_anchors(resolved)
    for occurrence in resolved {
      merge_finding(owned, owned_index, "r", "1", "s", "", anchors, occurrence)
    }
  }
  assert_eq(owned.length(), 1)
  assert_eq(owned[0].occurrences.length(), 2)
}

///|
test "the legacy scan reply lists each bare site id once" {
  // Two exact sites share one site id (a method and an impl); the reply's
  // `sites` keeps its earlier shape, one bare id each.
  let repository = exact_repository([exact_file("src/p/a.mbt", anchor_source)])
  let inventory = @inventory.Inventory::build(repository)
  let (graph, if_a, if_b) = anchor_graph()
  let (resolved, _) = resolve_occurrences(
    graph,
    enclosing_functions(graph),
    declaration_starts(inventory),
    repository,
    anchor_entry(),
    [if_a, if_b].iter(),
  )
  let (anchors, _) = exact_site_anchors(resolved)
  assert_eq(anchors.length(), 2)
  let finding : ScanFinding = {
    rule_id: "r",
    rule_version: "1",
    summary: "s",
    evidence: "",
    sites: anchors,
    occurrences: resolved,
  }
  match finding_json(finding) {
    Json::Object(m) =>
      inspect(
        m.get("sites").unwrap().stringify(),
        content="[\"m/p::T::f#body0\"]",
      )
    _ => fail("not an object")
  }
}
