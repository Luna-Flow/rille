// Mutation tests for the full validator. Each test starts from one valid
// dataset, changes exactly one thing, and asserts that validation rejects it.
// Several cases also recompute the manifest's own checksums, so a hash
// mismatch alone cannot be what catches the defect.

///|
fn mv_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn mv_body(name : String) -> String {
  "pub fn " +
  name +
  "(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
  "  if alpha_flag && beta_flag { return 1 }\n" +
  "  if alpha_flag && beta_flag { return 2 }\n" +
  "  0\n}\n"
}

///|
fn mv_dataset() -> Dataset raise {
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
          mv_file("src/p/a.mbt", mv_body("f")),
          mv_file("src/p/b.mbt", mv_body("g")),
        ],
        unknown_targets=[],
      ),
    ],
  )
  let scan = @scan.scan(
    repository,
    @inventory.Selection::none(),
    profile=@scan.Profile::Evidence,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4",
      commit: @graph.Known("abc"),
      module_commit: @graph.Known("def"),
    },
  )
  // The dataset cannot call the evidence package (it would be a cycle); an
  // evidence-profile dataset already has one artifact per candidate, which is
  // what these artifact-level mutations exercise.
  Dataset::build(scan)
}

///|
fn mv_files(dataset : Dataset) -> Map[String, String] {
  let files : Map[String, String] = Map([])
  for pair in dataset.files() {
    files[pair.0] = pair.1
  }
  files
}

///|
fn mv_object(json : Json) -> Map[String, Json] {
  match json {
    Json::Object(map) => map
    _ => Map([])
  }
}

///|
fn mv_text(map : Map[String, Json], key : String) -> String {
  match map.get(key) {
    Some(Json::String(value)) => value
    _ => ""
  }
}

///|
/// Rebuilds the view from a file map, as the CLI reader does.
fn mv_view(files : Map[String, String]) -> DatasetView raise {
  let manifest = parse_json(files.get("manifest.json").unwrap_or("{}"))
  let evidence : Map[String, String] = Map([])
  let graphs : Map[String, String] = Map([])
  for path, text in files {
    if path.has_prefix("evidence/") {
      evidence[path] = text
    } else if path.has_prefix("graphs/") {
      graphs[path] = text
    }
  }
  DatasetView::new(
    manifest~,
    entries=parse_jsonl(files.get("entries.jsonl").unwrap_or("")),
    candidates=parse_jsonl(files.get("candidates.jsonl").unwrap_or("")),
    diagnostics=parse_jsonl(files.get("diagnostics.jsonl").unwrap_or("")),
    statistics=parse_json(files.get("statistics.json").unwrap_or("null")),
    evidence~,
    graphs~,
  )
}

///|
fn mv_errors(files : Map[String, String]) -> Array[String] raise {
  validate_full(mv_view(files), files)
}

///|
fn mv_contains(errors : Array[String], needle : String) -> Bool {
  errors.iter().any(message => message.contains(needle))
}

///|
/// Recomputes every artifact reference and the dataset id from the current
/// file map, so the manifest is internally consistent again. A validator that
/// only compared hashes would then accept the mutated dataset.
fn mv_refresh(files : Map[String, String]) -> Unit raise {
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let analysis = mv_text(manifest, "analysis_key")
  // Graph owners come from the entry records.
  let owners : Map[String, String] = Map([])
  for entry in parse_jsonl(files.get("entries.jsonl").unwrap_or("")) {
    let map = mv_object(entry)
    let entry_object = mv_object(map.get("entry").unwrap_or(Json::null()))
    match map.get("graph") {
      Some(Json::String(path)) =>
        owners[path] = mv_text(entry_object, "entry_id")
      _ => ()
    }
  }
  let refs : Array[ArtifactRef] = []
  for path, text in files {
    if path == "manifest.json" {
      continue
    }
    let kind = if path.has_prefix("evidence/") {
      "evidence"
    } else if path.has_prefix("graphs/") {
      "graph"
    } else if path == "statistics.json" {
      "statistics"
    } else {
      path.clamped_view(end=path.length() - 6).to_owned()
    }
    let owner = if kind == "evidence" {
      Some(
        "cand-" + path.clamped_view(start=9, end=path.length() - 6).to_owned(),
      )
    } else if kind == "graph" {
      owners.get(path)
    } else {
      None
    }
    let records = if path.has_suffix(".jsonl") {
      Some(jsonl_record_count(text))
    } else {
      None
    }
    refs.push(ArtifactRef::new(path~, kind~, owner~, content=text, records~))
  }
  let revision = dataset_revision(analysis, refs)
  let rebuilt : Map[String, Json] = Map([])
  for key, value in manifest {
    rebuilt[key] = value
  }
  rebuilt["artifacts"] = Json::array(
    sorted_refs(refs).map(item => item.to_json()),
  )
  rebuilt["dataset_id"] = Json::string(revision)
  files["manifest.json"] = Json::object(rebuilt).stringify(indent=2) + "\n"
}

///|
fn mv_first_key(files : Map[String, String], prefix : String) -> String {
  for path, _ in files {
    if path.has_prefix(prefix) {
      return path
    }
  }
  ""
}

///|
test "a freshly written dataset validates completely" {
  let files = mv_files(mv_dataset())
  assert_eq(mv_errors(files), [])
}

///|
test "a missing evidence artifact is rejected even when it would be empty" {
  let files = mv_files(mv_dataset())
  let path = mv_first_key(files, "evidence/")
  assert_true(path != "")
  files.remove(path)
  mv_refresh(files)
  let errors = mv_errors(files)
  assert_true(mv_contains(errors, "has no evidence artifact"))
}

///|
test "a missing graph artifact is rejected" {
  let files = mv_files(mv_dataset())
  let path = mv_first_key(files, "graphs/")
  assert_true(path != "")
  files.remove(path)
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "missing graph artifact"))
}

///|
test "swapping two graph files is rejected even with valid checksums" {
  let files = mv_files(mv_dataset())
  let mut first = ""
  let mut second = ""
  for path, _ in files {
    if path.has_prefix("graphs/") {
      if first == "" {
        first = path
      } else if second == "" {
        second = path
      }
    }
  }
  assert_true(first != "" && second != "")
  let first_text = files.get(first).unwrap_or("")
  let second_text = files.get(second).unwrap_or("")
  files[first] = second_text
  files[second] = first_text
  mv_refresh(files)
  let errors = mv_errors(files)
  // The checksums are valid; the payloads are in the wrong place.
  assert_true(
    mv_contains(errors, "belongs to another entry") ||
    mv_contains(errors, "not owned by its entry"),
  )
}

///|
test "a modified graph payload is rejected" {
  let files = mv_files(mv_dataset())
  let path = mv_first_key(files, "graphs/")
  files[path] = files.get(path).unwrap_or("") + " "
  assert_true(mv_contains(mv_errors(files), "content digest does not match"))
}

///|
test "a graph edge that points nowhere is rejected with valid hashes" {
  let files = mv_files(mv_dataset())
  let path = mv_first_key(files, "graphs/")
  let text = files.get(path).unwrap_or("")
  let graph = mv_object(parse_json(text))
  let nodes = match graph.get("nodes") {
    Some(Json::Array(values)) => values
    _ => []
  }
  let rebuilt : Array[Json] = []
  let mut replaced = false
  for node in nodes {
    let map = mv_object(node)
    let edges = match map.get("edges") {
      Some(Json::Array(values)) => values
      _ => []
    }
    let new_edges : Array[Json] = []
    for edge in edges {
      let edge_map = mv_object(edge)
      let copy : Map[String, Json] = Map([])
      for key, value in edge_map {
        copy[key] = value
      }
      if !replaced {
        copy["to"] = Json::string("no-such-node")
        replaced = true
      }
      new_edges.push(Json::object(copy))
    }
    let node_copy : Map[String, Json] = Map([])
    for key, value in map {
      node_copy[key] = value
    }
    node_copy["edges"] = Json::array(new_edges)
    rebuilt.push(Json::object(node_copy))
  }
  let graph_copy : Map[String, Json] = Map([])
  for key, value in graph {
    graph_copy[key] = value
  }
  graph_copy["nodes"] = Json::array(rebuilt)
  files[path] = Json::object(graph_copy).stringify() + "\n"
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "edge points at a missing node"))
}

///|
test "a duplicate candidate is rejected with valid hashes" {
  let files = mv_files(mv_dataset())
  let text = files.get("candidates.jsonl").unwrap_or("")
  files["candidates.jsonl"] = text + text
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "duplicate candidate"))
}

///|
test "a duplicate graph node is rejected with valid hashes" {
  let files = mv_files(mv_dataset())
  let path = mv_first_key(files, "graphs/")
  let graph = mv_object(parse_json(files.get(path).unwrap_or("")))
  let nodes = match graph.get("nodes") {
    Some(Json::Array(values)) => values
    _ => []
  }
  let doubled : Array[Json] = nodes.copy()
  for node in nodes {
    doubled.push(node)
  }
  let graph_copy : Map[String, Json] = Map([])
  for key, value in graph {
    graph_copy[key] = value
  }
  graph_copy["nodes"] = Json::array(doubled)
  files[path] = Json::object(graph_copy).stringify() + "\n"
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "duplicate node"))
}

///|
test "corrupt JSONL is rejected with valid hashes" {
  let files = mv_files(mv_dataset())
  files["candidates.jsonl"] = files.get("candidates.jsonl").unwrap_or("") +
    "{not json}\n"
  mv_refresh(files)
  // The reader rejects invalid JSON before any record is loaded, so a raise is
  // the rejection: nothing may silently become an empty success.
  let rejected = try {
    ignore(mv_errors(files))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "an edited configuration with a stale id is rejected" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let configuration = mv_object(
    manifest.get("analysis_configuration").unwrap_or(Json::null()),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in configuration {
    copy[key] = value
  }
  copy["depth"] = Json::number(3.0)
  let rebuilt : Map[String, Json] = Map([])
  for key, value in manifest {
    rebuilt[key] = value
  }
  rebuilt["analysis_configuration"] = Json::object(copy)
  files["manifest.json"] = Json::object(rebuilt).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "analysis key does not match"))
}

///|
test "an edited source manifest with a stale id is rejected" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let inputs = mv_object(manifest.get("source_inputs").unwrap_or(Json::null()))
  let copy : Map[String, Json] = Map([])
  for key, value in inputs {
    copy[key] = value
  }
  copy["target"] = Json::string("js")
  let rebuilt : Map[String, Json] = Map([])
  for key, value in manifest {
    rebuilt[key] = value
  }
  rebuilt["source_inputs"] = Json::object(copy)
  files["manifest.json"] = Json::object(rebuilt).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "analysis key does not match"))
}

///|
test "edited statistics are rejected with valid hashes" {
  let files = mv_files(mv_dataset())
  let statistics = mv_object(
    parse_json(files.get("statistics.json").unwrap_or("{}")),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in statistics {
    copy[key] = value
  }
  match copy.get("deduplicated_candidates") {
    Some(Json::Number(value, ..)) =>
      copy["deduplicated_candidates"] = Json::number(value + 1.0)
    _ => copy["deduplicated_candidates"] = Json::number(99.0)
  }
  files["statistics.json"] = Json::object(copy).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "statistics"))
}

///|
test "an extra managed artifact is rejected" {
  let files = mv_files(mv_dataset())
  files["graphs/g-extra.json"] = "{}\n"
  mv_refresh(files)
  let errors = mv_errors(files)
  assert_true(mv_contains(errors, "not a rille.graph/1 document"))
}

///|
test "a transformation correctness claim without a transformation is rejected" {
  let files = mv_files(mv_dataset())
  let lines = files.get("candidates.jsonl").unwrap_or("").split("\n").collect()
  let rebuilt = StringBuilder()
  for line in lines {
    if line.trim() == "" {
      continue
    }
    let candidate = mv_object(parse_json(line.to_owned()))
    let copy : Map[String, Json] = Map([])
    for key, value in candidate {
      copy[key] = value
    }
    copy["transformation"] = Json::null()
    copy["transformation_correctness"] = Json::object(
      Map([("judgment", Json::string("proven"))]),
    )
    rebuilt.write_string(Json::object(copy).stringify() + "\n")
  }
  files["candidates.jsonl"] = rebuilt.to_string()
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "transformation correctness"))
}

///|
test "a path traversal in an artifact reference is rejected" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let artifacts = match manifest.get("artifacts") {
    Some(Json::Array(values)) => values
    _ => []
  }
  let rebuilt : Array[Json] = artifacts.copy()
  rebuilt.push(
    Json::object(
      Map([
        ("path", Json::string("../outside.json")),
        ("kind", Json::string("statistics")),
        ("bytes", Json::number(2.0)),
        ("sha256", Json::string(@inventory.digest_text("{}\n"))),
      ]),
    ),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in manifest {
    copy[key] = value
  }
  copy["artifacts"] = Json::array(rebuilt)
  files["manifest.json"] = Json::object(copy).stringify(indent=2) + "\n"
  let errors = mv_errors(files)
  assert_true(mv_contains(errors, "not normalized"))
}

///|
test "an old draft dataset schema is rejected explicitly" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in manifest {
    copy[key] = value
  }
  copy["schema"] = Json::string("rille.analysis/1")
  files["manifest.json"] = Json::object(copy).stringify(indent=2) + "\n"
  let errors = mv_errors(files)
  assert_true(
    mv_contains(errors, "unsupported dataset schema") &&
    mv_contains(errors, "rille.analysis/2"),
  )
}

///|
test "a dataset without a manifest is rejected" {
  let files = mv_files(mv_dataset())
  files.remove("manifest.json")
  let errors = mv_errors(files)
  assert_true(errors.length() > 0)
}

///|
test "an altered top-level profile is rejected without touching the configuration" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in manifest {
    copy[key] = value
  }
  copy["profile"] = Json::string("structural")
  files["manifest.json"] = Json::object(copy).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(
    mv_contains(mv_errors(files), "profile does not match the configuration"),
  )
}

///|
test "an altered findings_scope is rejected without touching the configuration" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in manifest {
    copy[key] = value
  }
  copy["findings_scope"] = Json::string("selected")
  files["manifest.json"] = Json::object(copy).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(
    mv_contains(
      mv_errors(files),
      "findings_scope does not match the configuration",
    ),
  )
}

///|
test "an altered snapshot id is rejected without touching the source inputs" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in manifest {
    copy[key] = value
  }
  let snapshot = mv_object(manifest.get("snapshot").unwrap_or(Json::null()))
  let snapshot_copy : Map[String, Json] = Map([])
  for key, value in snapshot {
    snapshot_copy[key] = value
  }
  snapshot_copy["id"] = Json::string("snapshot-bogus")
  copy["snapshot"] = Json::object(snapshot_copy)
  files["manifest.json"] = Json::object(copy).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(
    mv_contains(
      mv_errors(files),
      "snapshot id does not match the source inputs",
    ),
  )
}

///|
test "an altered source_snapshot_id is rejected" {
  let files = mv_files(mv_dataset())
  let manifest = mv_object(
    parse_json(files.get("manifest.json").unwrap_or("{}")),
  )
  let copy : Map[String, Json] = Map([])
  for key, value in manifest {
    copy[key] = value
  }
  copy["source_snapshot_id"] = Json::string("snapshot-bogus")
  files["manifest.json"] = Json::object(copy).stringify(indent=2) + "\n"
  mv_refresh(files)
  assert_true(
    mv_contains(
      mv_errors(files),
      "source_snapshot_id does not match the source inputs",
    ),
  )
}

///|
/// Rewrites candidates.jsonl, applying `mutate` to the first occurrence of the
/// first candidate that has one.
fn mv_mutate_first_occurrence(
  files : Map[String, String],
  mutate : (Map[String, Json]) -> Unit,
) -> Unit raise {
  let lines = files.get("candidates.jsonl").unwrap_or("").split("\n").collect()
  let rebuilt = StringBuilder()
  let mut done = false
  for line in lines {
    if line.trim() == "" {
      continue
    }
    let candidate = mv_object(parse_json(line.to_owned()))
    let occurrences = match candidate.get("occurrences") {
      Some(Json::Array(values)) => values
      _ => []
    }
    if !done && occurrences.length() > 0 {
      let occ = mv_object(occurrences[0])
      mutate(occ)
      let new_occurrences = occurrences.copy()
      new_occurrences[0] = Json::object(occ)
      let copy : Map[String, Json] = Map([])
      for key, value in candidate {
        copy[key] = value
      }
      copy["occurrences"] = Json::array(new_occurrences)
      rebuilt.write_string(Json::object(copy).stringify() + "\n")
      done = true
    } else {
      rebuilt.write_string(Json::object(candidate).stringify() + "\n")
    }
  }
  files["candidates.jsonl"] = rebuilt.to_string()
}

///|
test "an occurrence with an altered entry is rejected" {
  let files = mv_files(mv_dataset())
  mv_mutate_first_occurrence(files, occ => {
    let entry = mv_object(occ.get("entry").unwrap_or(Json::null()))
    entry["entry_id"] = Json::string("entry-bogus")
    occ["entry"] = Json::object(entry)
  })
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "unknown entry"))
}

///|
test "an occurrence with an altered node is rejected" {
  let files = mv_files(mv_dataset())
  mv_mutate_first_occurrence(files, occ => {
    occ["node"] = Json::string("no-such-node")
  })
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "missing node"))
}

///|
test "an occurrence with an altered site is rejected" {
  let files = mv_files(mv_dataset())
  mv_mutate_first_occurrence(files, occ => {
    let site = mv_object(occ.get("site").unwrap_or(Json::null()))
    site["function"] = Json::string("no_such_function")
    occ["site"] = Json::object(site)
  })
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "site does not match"))
}

///|
test "an occurrence with an altered span is rejected" {
  let files = mv_files(mv_dataset())
  mv_mutate_first_occurrence(files, occ => {
    let span = mv_object(occ.get("span").unwrap_or(Json::null()))
    span["start"] = Json::array([Json::number(99.0), Json::number(99.0)])
    occ["span"] = Json::object(span)
  })
  mv_refresh(files)
  assert_true(mv_contains(mv_errors(files), "span does not match"))
}

///|
/// The candidates file with the first candidate's sites replaced by
/// `change(sites)`.
fn mv_change_sites(
  files : Map[String, String],
  change : (Array[Json]) -> Array[Json],
) -> Unit raise {
  let lines = parse_jsonl(files.get("candidates.jsonl").unwrap_or(""))
  let first = mv_object(lines[0])
  let sites = match first.get("sites") {
    Some(Json::Array(items)) => items
    _ => []
  }
  let copy : Map[String, Json] = Map([])
  for key, value in first {
    copy[key] = value
  }
  copy["sites"] = Json::array(change(sites))
  lines[0] = Json::object(copy)
  files["candidates.jsonl"] = lines.map(l => l.stringify()).join("\n") + "\n"
  mv_refresh(files)
}

///|
test "an occurrence whose exact site is missing from the sites is rejected" {
  let files = mv_files(mv_dataset())
  mv_change_sites(files, sites => [sites[0]])
  assert_true(
    mv_contains(
      mv_errors(files),
      "has an occurrence whose site is not one of its sites",
    ),
  )
}

///|
test "a site with another owner than its occurrences is rejected" {
  // Same site id, owner erased: the relation compares the whole site.
  let files = mv_files(mv_dataset())
  mv_change_sites(files, sites => {
    sites.map(site => {
      let m : Map[String, Json] = Map([])
      for key, value in mv_object(site) {
        m[key] = value
      }
      m["declaration"] = Json::null()
      Json::object(m)
    })
  })
  let errors = mv_errors(files)
  assert_true(
    mv_contains(errors, "has an occurrence whose site is not one of its sites"),
  )
  assert_true(mv_contains(errors, "has a site with no occurrence"))
}
