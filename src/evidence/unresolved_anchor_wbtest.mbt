// A site of unknown owner is matched to the candidate's site of the same
// observed occurrence, never to another unknown-owner site of the same
// function and path.

///|
test "an unknown-owner anchor matches only the site of its own occurrence" {
  let span : @source.Span = {
    file: "src/p/a.mbt",
    start_line: 2,
    start_col: 1,
    end_line: 2,
    end_col: 2,
  }
  let (builder, root) = @graph.GraphBuilder::new(
    module_name="m",
    package_path="m/p",
    entry="f",
    depth=1,
    target="native",
    root=@graph.FnKey::new("m/p", "f"),
    span~,
  )
  let node = builder.add(root, Body, If(cond="alpha"), span)
  let site = builder.finish().node(node).unwrap().site
  let entry = @scan.EntryId::new(
    declaration=@inventory.DeclarationId::new(
      package_path="p",
      file="src/p/a.mbt",
      kind=@inventory.DeclarationKind::Free,
      owner="",
      name="f",
      start_line=1,
      start_col=1,
    ),
    depth=1,
  )
  let serialized = @dataset.EntryRef::new(entry~).serialized_id()
  let site_ref = (node_text : String) => {
    @dataset.SiteRef::new(
      function_package="p",
      function_name="f",
      path=site.path,
      declaration=None,
      unresolved=(serialized, node_text),
    )
  }
  let candidate = @dataset.Candidate::new(
    id=@dataset.CandidateId::new(snapshot="s", digest="d"),
    rule=@dataset.RuleConfig::new(id="r", version="1"),
    summary="s",
    evidence="",
    sites=[site_ref("n1"), site_ref("n2")],
    occurrences=[],
  )
  let anchor = (node_text : String) => {
    @scan.SiteAnchor::new(
      site~,
      declaration=None,
      unresolved=@scan.OccurrenceId::new(entry~, node=node_text),
    )
  }
  assert_eq(candidate_site(candidate, anchor("n1")), Some(site_ref("n1")))
  assert_eq(candidate_site(candidate, anchor("n2")), Some(site_ref("n2")))
  assert_eq(candidate_site(candidate, anchor("n3")), None)
  // An anchor with no owner and no occurrence matches neither.
  assert_eq(
    candidate_site(candidate, @scan.SiteAnchor::new(site~, declaration=None)),
    None,
  )
}
