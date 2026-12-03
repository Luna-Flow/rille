// The dataset: deterministic candidate ids within one snapshot, derived
// statistics, bounded queries, snapshot-bound cursors and stale-cursor
// rejection.

///|
fn ds_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn ds_repository() -> @inventory.Repository {
  let packages = [
    @inventory.RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files=[
        ds_file(
          "src/p/a.mbt", "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n  if alpha_flag && beta_flag { return 1 }\n  if alpha_flag && beta_flag { return 2 }\n  if alpha_flag || beta_flag { return 3 }\n  if alpha_flag || beta_flag { return 4 }\n  0\n}\n",
        ),
      ],
      unknown_targets=[],
    ),
  ]
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages~,
  )
}

///|
fn ds_scan() -> @scan.ScanResult raise {
  @scan.scan(
    ds_repository(),
    @inventory.Selection::new(packages=[], files=[], entries=[]),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("abc"),
      module_commit: @graph.Known("def"),
    },
  )
}

///|
fn ds_view(dataset : Dataset) -> DatasetView raise {
  let files = dataset.files()
  let mut manifest = Json::null()
  let mut entries_text = ""
  let mut candidates_text = ""
  let mut diagnostics_text = ""
  let mut statistics = Json::null()
  let evidence : Map[String, String] = Map([])
  let graphs : Map[String, String] = Map([])
  for pair in files {
    let (path, text) = pair
    if path == "manifest.json" {
      manifest = parse_json(text)
    } else if path == "entries.jsonl" {
      entries_text = text
    } else if path == "candidates.jsonl" {
      candidates_text = text
    } else if path == "diagnostics.jsonl" {
      diagnostics_text = text
    } else if path == "statistics.json" {
      statistics = parse_json(text)
    } else if path.has_prefix("evidence/") {
      evidence[path] = text
    } else if path.has_prefix("graphs/") {
      graphs[path] = text
    }
  }
  DatasetView::new(
    manifest~,
    entries=parse_jsonl(entries_text),
    candidates=parse_jsonl(candidates_text),
    diagnostics=parse_jsonl(diagnostics_text),
    statistics~,
    evidence~,
    graphs~,
  )
}

///|
// oracle: A
test "candidate ids are deterministic within a snapshot" {
  let first = Dataset::build(ds_scan())
  let second = Dataset::build(ds_scan())
  assert_eq(first.snapshot().id(), second.snapshot().id())
  let ids = first.candidates().map(c => c.id().text()).collect()
  let other = second.candidates().map(c => c.id().text()).collect()
  assert_eq(ids, other)
  assert_eq(first.statistics().deduplicated_candidates, ids.length())
  assert_eq(first.statistics().raw_candidates, first.raw_candidates())
}

///|
// oracle: A
test "bounded findings paginate with a snapshot-bound cursor" {
  let dataset = Dataset::build(ds_scan())
  let view = ds_view(dataset)
  let first = view.findings(
    filter=FindingFilter::none(),
    limit=1,
    cursor=None,
    max_output_bytes=None,
  )
  assert_eq(json_field(first, "total"), Some(Json::number(2)))
  assert_eq(json_field(first, "returned"), Some(Json::number(1)))
  assert_eq(json_field(first, "truncated"), Some(Json::boolean(true)))
  let next = match json_field(first, "next_cursor") {
    Some(Json::String(cursor)) => cursor
    _ => fail("expected a next cursor")
  }
  let second = view.findings(
    filter=FindingFilter::none(),
    limit=1,
    cursor=Some(next),
    max_output_bytes=None,
  )
  assert_eq(json_field(second, "offset"), Some(Json::number(1)))
  assert_eq(json_field(second, "returned"), Some(Json::number(1)))
  let stale = try
    view.findings(
      filter=FindingFilter::none(),
      limit=1,
      cursor=Some("v1:other:abc:0"),
      max_output_bytes=None,
    )
  catch {
    DatasetError::StaleCursor(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(stale)
}

///|
// oracle: A
test "a byte bound is never exceeded and shrinks the page" {
  let dataset = Dataset::build(ds_scan())
  let view = ds_view(dataset)
  // A page that fits the budget is returned with its real UTF-8 length.
  let page = view.findings(
    filter=FindingFilter::none(),
    limit=10,
    cursor=None,
    max_output_bytes=Some(4096),
  )
  assert_true(serialized_length(page) <= 4096)
  // A budget below one candidate is an explicit error, not a silent drop.
  let blocked = try {
    ignore(
      view.findings(
        filter=FindingFilter::none(),
        limit=10,
        cursor=None,
        max_output_bytes=Some(120),
      ),
    )
    false
  } catch {
    DatasetError::BudgetTooSmall(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(blocked)
}

///|
// oracle: A
test "inspect returns a bounded local graph" {
  let dataset = Dataset::build(ds_scan())
  let view = ds_view(dataset)
  let id = dataset.candidates().collect()[0].id().text()
  let summary = view.inspect(
    id~,
    view="summary",
    max_nodes=80,
    max_output_bytes=None,
  )
  assert_eq(
    json_field(summary, "schema"),
    Some(Json::string("rille.inspect/1")),
  )
  let graph = view.inspect(
    id~,
    view="graph",
    max_nodes=1,
    max_output_bytes=None,
  )
  let excerpt = json_field(graph, "graphs")
  match excerpt {
    Some(Json::Array(items)) =>
      if items.length() > 0 {
        assert_true(json_field(items[0], "graph") is Some(Json::Object(_)))
      }
    _ => fail("expected graph excerpts")
  }
}

///|
// oracle: A
test "dataset, source and configuration identities are distinct" {
  let dataset = Dataset::build(ds_scan())
  // The analysis key names the inputs; the dataset id names the bytes.
  assert_true(dataset.analysis_key() != dataset.snapshot().id())
  assert_true(dataset.configuration().id() != dataset.snapshot().id())
  let files = dataset.files()
  assert_true(dataset.dataset_id() != dataset.analysis_key())
  let view = ds_view(dataset)
  assert_eq(validate_metadata(view), [])
  // Full validation needs every stored file, including the manifest.
  let stored : Map[String, String] = Map([])
  for pair in files {
    stored[pair.0] = pair.1
  }
  assert_eq(validate_full(view, stored), [])
}

///|
// oracle: A
test "byte-limited cursors reconstruct the ordered candidate set" {
  let dataset = Dataset::build(ds_scan())
  let view = ds_view(dataset)
  let full = view.findings(
    filter=FindingFilter::none(),
    limit=10,
    cursor=None,
    max_output_bytes=None,
  )
  let all = json_array_field(full, "candidates").map(c => {
    json_string_field(c, "id").unwrap_or("")
  })
  let seen : Array[String] = []
  let mut cursor : String? = None
  for _ in 0..<8 {
    let page = view.findings(
      filter=FindingFilter::none(),
      limit=2,
      cursor~,
      max_output_bytes=Some(2500),
    )
    for candidate in json_array_field(page, "candidates") {
      seen.push(json_string_field(candidate, "id").unwrap_or(""))
    }
    cursor = match json_field(page, "next_cursor") {
      Some(Json::String(next)) => Some(next)
      _ => None
    }
    if cursor is None {
      break
    }
  }
  assert_eq(seen, all)
  assert_eq(seen.length(), all.length())
}

///|
// oracle: A
test "a tiny byte budget is an explicit error, never an empty success" {
  let dataset = Dataset::build(ds_scan())
  let view = ds_view(dataset)
  let rejected = try {
    ignore(
      view.findings(
        filter=FindingFilter::none(),
        limit=1,
        cursor=None,
        max_output_bytes=Some(10),
      ),
    )
    false
  } catch {
    DatasetError::BudgetTooSmall(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(rejected)
}

///|
// oracle: A
test "serialized length counts UTF-8 bytes and the newline" {
  assert_eq(serialized_length(Json::string("é")), 5)
  assert_eq(serialized_length(Json::string("a")), 4)
}

///|
// oracle: A
test "inspect applies a global node budget" {
  let dataset = Dataset::build(ds_scan())
  let view = ds_view(dataset)
  let id = dataset.candidates().collect()[0].id().text()
  let graph = view.inspect(
    id~,
    view="graph",
    max_nodes=1,
    max_output_bytes=None,
  )
  let mut total = 0
  for excerpt in json_array_field(graph, "graphs") {
    total += json_array_field(
      json_field(excerpt, "graph").unwrap_or(Json::null()),
      "nodes",
    ).length()
  }
  assert_true(total <= 1)
  assert_eq(json_field(graph, "truncated"), Some(Json::boolean(true)))
}

///|
// oracle: E
test "candidate identity encodes the declaration kind, not its reference" {
  let free = @inventory.DeclarationId::new(
    package_path="p",
    file="a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  )
  let inherent = @inventory.DeclarationId::new(
    package_path="p",
    file="a.mbt",
    kind=@inventory.DeclarationKind::Inherent,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  )
  // The display reference cannot tell them apart; the structured identity must.
  assert_eq(free.reference(), inherent.reference())
  let rule = RuleConfig::new(
    id="structural/repeated_condition_text",
    version="1",
  )
  let free_sites = [
    SiteRef::new(
      function_package="p",
      function_name="f",
      path="if0",
      declaration=Some(free),
    ),
  ]
  let inherent_sites = [
    SiteRef::new(
      function_package="p",
      function_name="f",
      path="if0",
      declaration=Some(inherent),
    ),
  ]
  assert_true(
    candidate_digest("snapshot-s", rule, free_sites, "summary") !=
    candidate_digest("snapshot-s", rule, inherent_sites, "summary"),
  )
}

///|
// oracle: E
test "candidate identity binds to the source snapshot" {
  let declaration = @inventory.DeclarationId::new(
    package_path="p",
    file="a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  )
  let rule = RuleConfig::new(
    id="structural/repeated_condition_text",
    version="1",
  )
  let sites = [
    SiteRef::new(
      function_package="p",
      function_name="f",
      path="if0",
      declaration=Some(declaration),
    ),
  ]
  assert_true(
    candidate_digest("snapshot-a", rule, sites, "summary") !=
    candidate_digest("snapshot-b", rule, sites, "summary"),
  )
  assert_eq(
    candidate_digest("snapshot-a", rule, sites, "summary"),
    candidate_digest("snapshot-a", rule, sites, "summary"),
  )
}
