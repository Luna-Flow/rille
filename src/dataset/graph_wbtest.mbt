// Stored graphs belong to exactly one entry. Two entries never share an
// artifact, a graph is found by its entry identity rather than by display
// text, and reading an excerpt never rewrites the graph it came from.

///|
fn gw_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn gw_body(name : String) -> String {
  "pub fn " +
  name +
  "(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
  "  if alpha_flag && beta_flag { return 1 }\n" +
  "  if alpha_flag && beta_flag { return 2 }\n" +
  "  0\n" +
  "}\n"
}

///|
fn gw_repository() -> @inventory.Repository {
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=[
          gw_file("src/p/a.mbt", gw_body("f")),
          gw_file("src/p/b.mbt", gw_body("g")),
        ],
        unknown_targets=[],
      ),
    ],
  )
}

///|
fn gw_scan() -> @scan.ScanResult raise {
  @scan.scan(
    gw_repository(),
    @inventory.Selection::new(packages=[], files=[], entries=[]),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-a"),
      module_commit: @graph.Known("module-a"),
    },
  )
}

///|
fn gw_graph_files(dataset : Dataset) -> Map[String, String] {
  let graphs : Map[String, String] = Map([])
  for pair in dataset.files() {
    if pair.0.has_prefix("graphs/") {
      graphs[pair.0] = pair.1
    }
  }
  graphs
}

///|
fn gw_json_field(json : Json, key : String) -> Json? {
  match json {
    Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn gw_json_text(json : Json, key : String) -> String? {
  match gw_json_field(json, key) {
    Some(Json::String(value)) => Some(value)
    _ => None
  }
}

///|
/// The declared function name of a graph's root node.
fn gw_root_name(graph_text : String) -> String? raise {
  let document = parse_json(graph_text)
  let root = gw_json_text(document, "root")
  let nodes = match gw_json_field(document, "nodes") {
    Some(Json::Array(values)) => values
    _ => []
  }
  for node in nodes {
    if gw_json_text(node, "id") == root {
      match gw_json_text(node, "function") {
        Some(function_value) => {
          let parts = function_value
            .split("::")
            .map(part => part.to_owned())
            .collect()
          return Some(parts[parts.length() - 1])
        }
        None => return None
      }
    }
  }
  None
}

///|
test "each entry owns its own graph artifact" {
  let dataset = Dataset::build(gw_scan())
  let entries = dataset.entries().collect()
  assert_eq(entries.length(), 2)
  let refs : Array[String] = []
  for entry in entries {
    match entry.graph_ref() {
      Some(reference) => {
        assert_true(reference.has_prefix("g-"))
        assert_eq(reference.length(), 66)
        refs.push(reference)
      }
      None => fail("an entry with a graph has no artifact id")
    }
  }
  assert_true(refs[0] != refs[1])
  let graphs = gw_graph_files(dataset)
  assert_eq(graphs.length(), 2)
  assert_true(graphs.contains("graphs/" + refs[0] + ".json"))
  assert_true(graphs.contains("graphs/" + refs[1] + ".json"))
  // Each graph is the graph of its own declaration: replacing one with the
  // other would show the wrong function name at its root.
  let names : Array[String] = []
  for entry in entries {
    let text = match entry.graph_ref() {
      Some(reference) =>
        graphs.get("graphs/" + reference + ".json").unwrap_or("")
      None => ""
    }
    match gw_root_name(text) {
      Some(name) => names.push(name)
      None => fail("the stored graph has no root function name")
    }
  }
  let expected = entries.map(entry => entry.id().name())
  assert_eq(names, expected)
}

///|
test "a graph artifact id is scoped by the exact entry" {
  let declaration = @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  )
  let zero = EntryRef::new(entry=@scan.EntryId::new(declaration~, depth=0))
  let one = EntryRef::new(entry=@scan.EntryId::new(declaration~, depth=1))
  let first = graph_artifact_id("snapshot-a", "config-a", zero)
  // Same node ids in two graphs are not a reason to share an artifact: the
  // entry identity, not the node id, decides.
  assert_true(first != graph_artifact_id("snapshot-a", "config-a", one))
  assert_true(first != graph_artifact_id("snapshot-b", "config-a", zero))
  assert_true(first != graph_artifact_id("snapshot-a", "config-b", zero))
  assert_eq(first, graph_artifact_id("snapshot-a", "config-a", zero))
}

///|
test "reading a graph excerpt does not rewrite the stored graph" {
  let dataset = Dataset::build(gw_scan())
  let before = gw_graph_files(dataset)
  let view = ds_view(dataset)
  let candidate = dataset.candidates().collect()[0]
  let first = view.inspect(
    id=candidate.id().text(),
    view="graph",
    max_nodes=80,
    max_output_bytes=None,
  ) catch {
    e => fail("inspect failed: \{e}")
  }
  let second = view.inspect(
    id=candidate.id().text(),
    view="graph",
    max_nodes=80,
    max_output_bytes=None,
  ) catch {
    e => fail("inspect failed: \{e}")
  }
  // The response is identical, and the source graph is byte-identical after
  // both reads: an excerpt is a new object, never a mutation of the stored one.
  assert_eq(first.stringify(), second.stringify())
  let after = gw_graph_files(dataset)
  assert_eq(before.length(), after.length())
  for pair in before {
    assert_eq(after.get(pair.0), Some(pair.1))
  }
  // The excerpt names what it left out.
  assert_true(gw_json_field(first, "graphs") is Some(_))
}

///|
test "an entry without a graph has no artifact" {
  // A declaration that the resolver cannot draw still yields an entry, but no
  // graph artifact and no reference to one. Roots are drawn by exact
  // declaration identity, so two same-named functions in different files are
  // both drawable; the same file listed twice gives two declarations with one
  // exact identity, which the resolver refuses rather than picking one.
  let repository = @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=[
          gw_file("src/p/a.mbt", gw_body("f")),
          gw_file("src/p/a.mbt", gw_body("f")),
        ],
        unknown_targets=[],
      ),
    ],
  )
  let result = @scan.scan(
    repository,
    @inventory.Selection::new(packages=[], files=[], entries=[]),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-a"),
      module_commit: @graph.Known("module-a"),
    },
  )
  let dataset = Dataset::build(result)
  let graphs = gw_graph_files(dataset)
  assert_eq(graphs.length(), 0)
  let mut seen = 0
  for entry in dataset.entries() {
    seen += 1
    assert_true(entry.graph_ref() is None)
    match entry.status() {
      @inventory.CoverageStatus::Failed =>
        assert_true(entry.reasons().collect().length() > 0)
      _ => fail("an undrawable entry must not be complete")
    }
  }
  assert_true(seen > 0)
}

///|
/// The `span.file` of an excerpt's root node, or None when it cannot be read.
fn gw_excerpt_root_file(excerpt : Json) -> String? {
  let root = match gw_json_text(excerpt, "root") {
    Some(root) => root
    None => return None
  }
  let nodes = match gw_json_field(excerpt, "nodes") {
    Some(Json::Array(values)) => values
    _ => return None
  }
  for node in nodes {
    if gw_json_text(node, "id") == Some(root) {
      match gw_json_field(node, "span") {
        Some(Json::Object(span)) =>
          return match span.get("file") {
            Some(Json::String(file)) => Some(file)
            _ => None
          }
        _ => return None
      }
    }
  }
  None
}

///|
test "inspect resolves each occurrence's graph by exact entry identity" {
  let dataset = Dataset::build(gw_scan())
  let view = ds_view(dataset)
  let seen : Array[String] = []
  for candidate_json in view.candidates() {
    let id = match gw_json_text(candidate_json, "id") {
      Some(id) => id
      None => continue
    }
    let document = view.inspect(
      id~,
      view="graph",
      max_nodes=80,
      max_output_bytes=None,
    ) catch {
      e => fail("inspect failed: \{e}")
    }
    let graphs = match gw_json_field(document, "graphs") {
      Some(Json::Array(values)) => values
      _ => fail("the inspect response has no graphs field")
    }
    for item in graphs {
      let entry = match gw_json_field(item, "entry") {
        Some(entry) => entry
        None => fail("a graph excerpt has no entry")
      }
      let entry_file = match gw_json_field(entry, "declaration") {
        Some(Json::Object(declaration)) =>
          match declaration.get("file") {
            Some(Json::String(file)) => file
            _ => ""
          }
        _ => ""
      }
      assert_true(entry_file != "")
      let excerpt = match gw_json_field(item, "graph") {
        Some(excerpt) => excerpt
        None => continue
      }
      assert_eq(gw_excerpt_root_file(excerpt), Some(entry_file))
      seen.push(entry_file)
    }
  }
  // Both entries were inspected: the first entry's occurrences must never be
  // answered from the last entry's graph.
  assert_true(seen.contains("src/p/a.mbt"))
  assert_true(seen.contains("src/p/b.mbt"))
}
