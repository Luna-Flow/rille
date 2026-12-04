// The compact projection, bounded pagination, grouping and batch inspection
// (v0.0.5). These tests build dataset views from records directly, so they can
// state exact expectations about ordering, identity and read counts.

///|
fn cw_manifest(dataset : String, profile : String) -> Json {
  {
    "dataset_id": dataset,
    "snapshot": { "id": "snapshot-x", "module": "m", "target": "native" },
    "configuration": { "profile": profile },
  }
}

///|
fn cw_site(package_path : String, name : String, logic_path : String) -> Json {
  {
    "package": package_path,
    "function": name,
    "path": logic_path,
    "site": package_path + "::" + name + "#" + logic_path,
    "declaration": null,
  }
}

///|
fn cw_occurrence(
  entry_id : String,
  node : String,
  site : Json,
  file : String,
  start_line : Int32,
  start_col : Int32,
  end_line : Int32,
  end_col : Int32,
  declaration_name : String,
) -> Json {
  {
    "entry": {
      "entry_id": entry_id,
      "declaration": {
        "package": "p",
        "file": file,
        "kind": "fn",
        "owner": "",
        "name": declaration_name,
        "start": [start_line, 1],
      },
      "depth": 1,
      "display": "p::" + declaration_name,
    },
    "node": node,
    "site": site,
    "span": {
      "file": file,
      "start": [start_line, start_col],
      "end": [end_line, end_col],
    },
  }
}

///|
fn cw_judgment(judgment : String, reason : String) -> Json {
  { "judgment": judgment, "reason": reason }
}

///|
fn cw_candidate(
  id : String,
  rule : String,
  sites : Array[Json],
  occurrences : Array[Json],
  evidence_ids : Array[Json],
) -> Json {
  {
    "id": id,
    "snapshot": "s",
    "sort_key": rule + "|" + id,
    "rule": rule,
    "rule_version": "1",
    "summary": "summary of " + id,
    "evidence": "e",
    "sites": sites,
    "site_packages": [],
    "site_files": [],
    "occurrences": occurrences,
    "evidence_ids": evidence_ids,
    "obligation_status": cw_judgment("unknown", "not proven"),
    "transformation": null,
    "transformation_correctness": cw_judgment(
      "unknown", "no transformation was specified",
    ),
    "benefit": { "kind": "unknown", "reason": "not measured" },
  }
}

///|
fn cw_evidence(
  id : String,
  candidate : String,
  proposition : String,
  judgment : String,
  necessary : Bool,
) -> Json {
  {
    "id": id,
    "candidate": candidate,
    "dataset": "dataset-x",
    "proposition": proposition,
    "judgment": if judgment == "proven" {
      { "judgment": judgment, "verification": "checked " + proposition }
    } else {
      { "judgment": judgment, "reason": "because " + proposition }
    },
    "model": null,
    "assumptions": [],
    "verification_method": "method",
    "necessary": necessary,
    "details": "",
  }
}

///|
fn cw_view(
  candidates : Array[Json],
  evidence : Map[String, String],
  profile : String,
) -> DatasetView {
  DatasetView::new(
    manifest=cw_manifest("dataset-x", profile),
    entries=[],
    candidates~,
    diagnostics=[],
    statistics=Json::null(),
    evidence~,
    graphs=Map([]),
  )
}

///|
/// A loader that fails on any read: the metadata-only path must not call it.
fn cw_no_reads(path : String) -> String raise DatasetError {
  raise InvalidJson(message="unexpected read of " + path)
}

///|
/// The loader of a test fixture: exactly the files the test provides.
fn cw_loader(
  files : Map[String, String],
) -> (String) -> String raise DatasetError {
  path => {
    match files.get(path) {
      Some(text) => text
      None => raise InvalidJson(message="unexpected read of " + path)
    }
  }
}

///|
fn cw_component(page : Json, key : String) -> Json {
  json_field(page, key).unwrap_or(Json::null())
}

///|
fn cw_items(page : Json) -> Array[Json] {
  json_array_field(page, "candidates")
}

///|
fn cw_string(json : Json, key : String) -> String {
  match json_field(json, key) {
    Some(Json::String(text)) => text
    _ => ""
  }
}

///|
fn cw_number(json : Json, key : String) -> Int32 {
  match json_field(json, key) {
    Some(Json::Number(value, ..)) => value.to_int()
    _ => -1
  }
}

///|
fn cw_strings(json : Json, key : String) -> Array[String] {
  json_array_field(json, key).map(item => {
    match item {
      Json::String(text) => text
      _ => ""
    }
  })
}

///|
fn cw_compact_page(
  view : DatasetView,
  limit : Int32,
  budget : Int32?,
  with_evidence : Bool,
  io : QueryIo,
) -> Json raise DatasetError {
  view.findings_compact(
    filter=FindingFilter::none(),
    limit~,
    cursor=None,
    max_output_bytes=budget,
    with_evidence~,
    io~,
  )
}

///|
/// Whether a dataset action is refused.
fn cw_refused(action : () -> Unit raise DatasetError) -> Bool {
  try {
    action()
    false
  } catch {
    _ => true
  }
}

///|
test "compact: a repeated occurrence from two roots counts once per site" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "m/p::f/body0", site, "p/f.mbt", 3, 3, 5, 4, "f"),
    cw_occurrence("entry-b", "m/p::f/body0", site, "p/f.mbt", 3, 3, 5, 4, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let page = cw_compact_page(view, 10, None, false, io)
  let items = cw_items(page)
  assert_eq(items.length(), 1)
  assert_eq(cw_number(items[0], "distinct_site_count"), 1)
  assert_eq(cw_number(items[0], "occurrence_count"), 2)
  let first = cw_component(items[0], "first_site")
  assert_eq(cw_string(first, "site"), "p::f#body0")
}

///|
test "compact: a numeric line order puts 2 before 10" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n10", site, "p/f.mbt", 10, 3, 12, 4, "f"),
    cw_occurrence("entry-b", "n2", site, "p/f.mbt", 2, 7, 4, 8, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let page = cw_compact_page(view, 10, None, false, io)
  let first = cw_component(cw_items(page)[0], "first_site")
  match json_field(first, "start") {
    Some(Json::Array(pair)) =>
      match pair[0] {
        Json::Number(value, ..) => assert_eq(value.to_int(), 2)
        _ => fail("start is not a number")
      }
    _ => fail("first_site has no start")
  }
}

///|
test "compact: one display name in two packages stays two sites" {
  let left = cw_site("a/x", "f", "body0")
  let right = cw_site("b/x", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "a", left, "a/x/f.mbt", 1, 1, 2, 2, "f"),
    cw_occurrence("entry-b", "b", right, "b/x/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [left, right], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let item = cw_items(cw_compact_page(view, 10, None, false, io))[0]
  assert_eq(cw_number(item, "distinct_site_count"), 2)
  assert_eq(cw_strings(item, "packages"), ["m/a/x", "m/b/x"])
}

///|
test "compact: a candidate with no occurrence reports no location" {
  let view = cw_view(
    [cw_candidate("cand-1", "r", [], [], [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let item = cw_items(cw_compact_page(view, 10, None, false, io))[0]
  assert_true(json_field(item, "first_site") is Some(Json::Null))
  assert_eq(cw_number(item, "distinct_site_count"), 0)
  assert_eq(cw_number(item, "occurrence_count"), 0)
  assert_eq(cw_string(item, "next_action"), "resolve_location")
}

///|
test "compact: a malformed span is a dataset error" {
  let site = cw_site("p", "f", "body0")
  let broken = cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f")
  let occurrence = match broken {
    Json::Object(map) => {
      map["span"] = Json::string("not a span")
      Json::object(map)
    }
    _ => broken
  }
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], [occurrence], [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => ignore(cw_compact_page(view, 10, None, false, io))),
  )
}

///|
test "compact: the metadata-only page reads no artifact" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [Json::string("ev-1")])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  ignore(cw_compact_page(view, 10, None, false, io))
  assert_eq(io.reads(), 0)
}

///|
test "compact: evidence is read once per listed candidate" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let candidate = cw_candidate("cand-1", "r", [site], occurrences, [
    Json::string("ev-1"),
  ])
  let evidence : Map[String, String] = Map([])
  evidence["evidence/1.jsonl"] = cw_evidence(
      "ev-1", "cand-1", "proposition", "unknown", true,
    ).stringify() +
    "\n"
  let view = cw_view([candidate], evidence, "evidence")
  let io = QueryIo::new(loader=cw_loader(evidence))
  let page = cw_compact_page(view, 10, None, true, io)
  assert_eq(io.reads(), 1)
  let summary = cw_component(cw_items(page)[0], "evidence_summary")
  assert_eq(cw_string(summary, "status"), "available")
  let raw = cw_component(summary, "raw_judgment_counts")
  assert_eq(cw_number(raw, "unknown"), 1)
  assert_eq(cw_number(raw, "proven"), 0)
  assert_eq(cw_number(summary, "structural_observation_count"), 1)
}

///|
test "compact: a declared evidence id with no record is an error" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let candidate = cw_candidate("cand-1", "r", [site], occurrences, [
    Json::string("ev-1"),
  ])
  let evidence : Map[String, String] = Map([])
  evidence["evidence/1.jsonl"] = ""
  let view = cw_view([candidate], evidence, "evidence")
  let io = QueryIo::new(loader=cw_loader(evidence))
  assert_true(
    cw_refused(() => ignore(cw_compact_page(view, 10, None, true, io))),
  )
}

///|
test "compact: the budget accepts exactly B bytes and refuses B-1" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let page = cw_compact_page(view, 10, None, false, io)
  let exact = serialized_length(page)
  ignore(cw_compact_page(view, 10, Some(exact), false, io))
  assert_true(
    cw_refused(() => {
      ignore(cw_compact_page(view, 10, Some(exact - 1), false, io))
    }),
  )
}

///|
test "compact: a v1 cursor is not reinterpreted as compact" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => {
      ignore(
        view.findings_compact(
          filter=FindingFilter::none(),
          limit=10,
          cursor=Some("v1:dataset-x:digest:0"),
          max_output_bytes=None,
          with_evidence=false,
          io~,
        ),
      )
    }),
  )
}

///|
test "compact: an overflowing cursor offset is invalid" {
  let view = cw_view([], Map([]), "evidence")
  let io = QueryIo::new(loader=cw_no_reads)
  let cursor = "v2:dataset-x:" +
    filter_digest(FindingFilter::none()) +
    ":compact:0:99999999999999999999"
  assert_true(
    cw_refused(() => {
      ignore(
        view.findings_compact(
          filter=FindingFilter::none(),
          limit=10,
          cursor=Some(cursor),
          max_output_bytes=None,
          with_evidence=false,
          io~,
        ),
      )
    }),
  )
}

///|
test "groups: the aggregation equals an independent reference" {
  let site_a = cw_site("p", "f", "body0")
  let site_b = cw_site("p", "f", "body1")
  let site_c = cw_site("q", "g", "body0")
  let occurrence = (site : Json, line : Int32) => {
    cw_occurrence("entry", "n", site, "p/f.mbt", line, 1, line, 2, "f")
  }
  let candidates = [
    cw_candidate(
      "cand-1",
      "rule-a",
      [site_a, site_b],
      [occurrence(site_a, 1), occurrence(site_b, 2)],
      [Json::string("ev-1")],
    ),
    cw_candidate(
      "cand-2",
      "rule-a",
      [site_b, site_c],
      [occurrence(site_b, 3), occurrence(site_c, 4)],
      [Json::string("ev-2")],
    ),
    cw_candidate("cand-3", "rule-b", [site_c], [occurrence(site_c, 5)], []),
  ]
  let view = cw_view(candidates, Map([]), "evidence")
  let groups = view.finding_groups(
    filter=FindingFilter::none(),
    max_output_bytes=None,
  )
  assert_eq(cw_string(groups, "schema"), "rille.finding-groups/1")
  assert_eq(cw_number(groups, "selected_total"), 3)
  let items = json_array_field(groups, "groups")
  assert_eq(items.length(), 2)
  assert_eq(cw_string(items[0], "rule"), "rule-a")
  assert_eq(cw_number(items[0], "candidate_count"), 2)
  assert_eq(cw_number(items[0], "occurrence_count"), 4)
  // Sites a, b and c: two candidates, three distinct sites in the union.
  assert_eq(cw_number(items[0], "distinct_site_count"), 3)
  assert_eq(cw_number(items[0], "evidence_id_count"), 2)
  assert_eq(cw_string(items[1], "rule"), "rule-b")
  assert_eq(cw_number(items[1], "candidate_count"), 1)
  assert_eq(cw_number(items[1], "distinct_site_count"), 1)
}

///|
test "groups: an empty selection is a zero total, not an error" {
  let view = cw_view([], Map([]), "evidence")
  let groups = view.finding_groups(
    filter=FindingFilter::none(),
    max_output_bytes=None,
  )
  assert_eq(cw_number(groups, "selected_total"), 0)
  assert_eq(json_array_field(groups, "groups").length(), 0)
}

///|
test "batch: one id keeps the single inspect shape" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let document = view.inspect_batch(
    ids=["cand-1"],
    view="summary",
    max_nodes=80,
    max_output_bytes=None,
    io~,
  )
  assert_eq(cw_string(document, "schema"), "rille.inspect/1")
  assert_eq(io.reads(), 0)
}

///|
test "batch: an unknown id fails before any read" {
  let view = cw_view([], Map([]), "evidence")
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-missing"],
          view="evidence",
          max_nodes=80,
          max_output_bytes=None,
          io~,
        ),
      )
    }),
  )
  assert_eq(io.reads(), 0)
}

///|
test "batch: each planned artifact is read once for several ids" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let candidate_a = cw_candidate("cand-1", "r", [site], occurrences, [
    Json::string("ev-1"),
  ])
  let candidate_b = cw_candidate("cand-2", "r", [site], occurrences, [
    Json::string("ev-1"),
  ])
  let evidence : Map[String, String] = Map([])
  evidence["evidence/1.jsonl"] = cw_evidence(
      "ev-1", "cand-1", "p", "unknown", true,
    ).stringify() +
    "\n"
  evidence["evidence/2.jsonl"] = cw_evidence(
      "ev-1", "cand-2", "p", "unknown", true,
    ).stringify() +
    "\n"
  let view = cw_view([candidate_a, candidate_b], evidence, "evidence")
  let io = QueryIo::new(loader=cw_loader(evidence))
  ignore(
    view.inspect_batch(
      ids=["cand-1", "cand-2"],
      view="evidence",
      max_nodes=80,
      max_output_bytes=None,
      io~,
    ),
  )
  assert_eq(io.reads(), 2)
}

///|
test "batch: a node budget too small for every id fails" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let graph : Json = {
    "schema": "rille.graph/1",
    "nodes": [{ "id": "n", "kind": "if", "cond": "a", "edges": [] }],
  }
  let graphs : Map[String, String] = Map([])
  graphs["graphs/g.json"] = graph.stringify()
  let entries : Array[Json] = [
    {
      "entry": {
        "entry_id": "entry-a",
        "declaration": {
          "package": "p",
          "file": "p/f.mbt",
          "kind": "fn",
          "owner": "",
          "name": "f",
          "start": [1, 1],
        },
        "depth": 1,
        "display": "p::f",
      },
      "file": "p/f.mbt",
      "status": "complete",
      "reasons": [],
      "nodes": 1,
      "graph": "graphs/g.json",
    },
  ]
  let candidate = cw_candidate("cand-1", "r", [site], occurrences, [])
  let view = DatasetView::new(
    manifest=cw_manifest("dataset-x", "evidence"),
    entries~,
    candidates=[candidate],
    diagnostics=[],
    statistics=Json::null(),
    evidence=Map([]),
    graphs~,
  )
  let io = QueryIo::new(loader=cw_loader(graphs))
  // The first id consumes the only node of the budget.
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-1", "cand-1"],
          view="graph",
          max_nodes=1,
          max_output_bytes=None,
          io~,
        ),
      )
    }),
  )
}

///|
test "compact: a structural dataset reports evidence as not requested" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], occurrences, [])],
    Map([]),
    "structural",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let page = cw_compact_page(view, 10, None, true, io)
  let summary = cw_component(cw_items(page)[0], "evidence_summary")
  assert_eq(cw_string(summary, "status"), "not_requested")
  assert_true(json_field(summary, "raw_judgment_counts") is Some(Json::Null))
  assert_eq(io.reads(), 0)
}

///|
/// The exact emitted size of a document: compact JSON plus one newline, which
/// is what the CLI prints.
fn cw_emitted_bytes(document : Json) -> Int32 {
  serialized_length(document)
}

///|
/// A view whose candidates carry a non-ASCII summary, so a byte budget cannot
/// be confused with a character count.
fn cw_utf8_view() -> DatasetView {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let candidate = cw_candidate("cand-1", "r", [site], occurrences, [])
  let with_text = match candidate {
    Json::Object(map) => {
      map["summary"] = Json::string(
        "重复条件：检查是否可安全合并",
      )
      Json::object(map)
    }
    _ => candidate
  }
  cw_view([with_text], Map([]), "evidence")
}

///|
test "inspect budget: one id is held to the exact emitted byte budget" {
  let view = cw_utf8_view()
  let io = QueryIo::new(loader=cw_no_reads)
  let document = view.inspect_batch(
    ids=["cand-1"],
    view="summary",
    max_nodes=80,
    max_output_bytes=None,
    io~,
  )
  let exact = cw_emitted_bytes(document)
  // B succeeds and is byte-identical, B+1 also succeeds unchanged.
  let at_budget = view.inspect_batch(
    ids=["cand-1"],
    view="summary",
    max_nodes=80,
    max_output_bytes=Some(exact),
    io~,
  )
  assert_eq(at_budget.stringify(), document.stringify())
  let above = view.inspect_batch(
    ids=["cand-1"],
    view="summary",
    max_nodes=80,
    max_output_bytes=Some(exact + 1),
    io~,
  )
  assert_eq(above.stringify(), document.stringify())
  // B-1 cannot fit the same response.
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-1"],
          view="summary",
          max_nodes=80,
          max_output_bytes=Some(exact - 1),
          io~,
        ),
      )
    }),
  )
}

///|
test "inspect budget: the batch envelope is held to the byte budget" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let view = cw_view(
    [
      cw_candidate("cand-1", "r", [site], occurrences, []),
      cw_candidate("cand-2", "r", [site], occurrences, []),
    ],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let document = view.inspect_batch(
    ids=["cand-1", "cand-2"],
    view="summary",
    max_nodes=80,
    max_output_bytes=None,
    io~,
  )
  assert_eq(cw_string(document, "schema"), "rille.inspect-batch/1")
  let exact = cw_emitted_bytes(document)
  ignore(
    view.inspect_batch(
      ids=["cand-1", "cand-2"],
      view="summary",
      max_nodes=80,
      max_output_bytes=Some(exact),
      io~,
    ),
  )
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-1", "cand-2"],
          view="summary",
          max_nodes=80,
          max_output_bytes=Some(exact - 1),
          io~,
        ),
      )
    }),
  )
}

///|
test "inspect budget: invalid limits are refused before any read" {
  let view = cw_utf8_view()
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-1"],
          view="summary",
          max_nodes=80,
          max_output_bytes=Some(0),
          io~,
        ),
      )
    }),
  )
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-1"],
          view="summary",
          max_nodes=0,
          max_output_bytes=None,
          io~,
        ),
      )
    }),
  )
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=[],
          view="summary",
          max_nodes=80,
          max_output_bytes=None,
          io~,
        ),
      )
    }),
  )
  assert_eq(io.reads(), 0)
}

///|
test "inspect budget: more than 32 ids is refused" {
  let view = cw_utf8_view()
  let io = QueryIo::new(loader=cw_no_reads)
  let ids : Array[String] = []
  let mut i = 0
  while i < 33 {
    ids.push("cand-1")
    i += 1
  }
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids~,
          view="summary",
          max_nodes=80,
          max_output_bytes=None,
          io~,
        ),
      )
    }),
  )
}

///|
test "inspect budget: an unknown id fails before any artifact read" {
  let view = cw_utf8_view()
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => {
      ignore(
        view.inspect_batch(
          ids=["cand-1", "cand-2"],
          view="evidence",
          max_nodes=80,
          max_output_bytes=None,
          io~,
        ),
      )
    }),
  )
  assert_eq(io.reads(), 0)
}

///|
test "compact: a reversed span is a dataset error" {
  let site = cw_site("p", "f", "body0")
  let occurrence = cw_occurrence(
    "entry-a", "n", site, "p/f.mbt", 9, 3, 4, 2, "f",
  )
  let view = cw_view(
    [cw_candidate("cand-1", "r", [site], [occurrence], [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => ignore(cw_compact_page(view, 10, None, false, io))),
  )
}

///|
test "compact: a missing occurrence array is a dataset error" {
  let candidate = cw_candidate("cand-1", "r", [], [], [])
  let broken = match candidate {
    Json::Object(map) => {
      ignore(map.remove("occurrences"))
      Json::object(map)
    }
    _ => candidate
  }
  let view = cw_view([broken], Map([]), "evidence")
  let io = QueryIo::new(loader=cw_no_reads)
  assert_true(
    cw_refused(() => ignore(cw_compact_page(view, 10, None, false, io))),
  )
}

///|
test "compact: an evidence record from another dataset is an error" {
  let site = cw_site("p", "f", "body0")
  let occurrences = [
    cw_occurrence("entry-a", "n", site, "p/f.mbt", 1, 1, 2, 2, "f"),
  ]
  let candidate = cw_candidate("cand-1", "r", [site], occurrences, [
    Json::string("ev-1"),
  ])
  let record = cw_evidence("ev-1", "cand-1", "p", "unknown", true)
  let alien = match record {
    Json::Object(map) => {
      map["dataset"] = Json::string("dataset-other")
      Json::object(map)
    }
    _ => record
  }
  let evidence : Map[String, String] = Map([])
  evidence["evidence/1.jsonl"] = alien.stringify() + "\n"
  let view = cw_view([candidate], evidence, "evidence")
  let io = QueryIo::new(loader=cw_loader(evidence))
  assert_true(
    cw_refused(() => ignore(cw_compact_page(view, 10, None, true, io))),
  )
}

///|
test "query: a findings cursor offset past Int32 is invalid, never wrapped" {
  let filter = FindingFilter::none()
  let cursor = (offset : String) => {
    "v1:dataset-x:" + filter_digest(filter) + ":" + offset
  }
  assert_eq(parse_cursor(cursor("2147483647"), "dataset-x", filter), 2147483647)
  // 4294967296 wrapped to 0 before the offset was overflow-checked.
  for offset in ["2147483648", "4294967296", "99999999999999999999"] {
    let refused = try {
      ignore(parse_cursor(cursor(offset), "dataset-x", filter))
      false
    } catch {
      InvalidCursor(..) => true
      _ => false
    }
    assert_true(refused)
  }
}

///|
fn cw_owned_site(logic_path : String, declaration : String) -> Json {
  {
    "package": "p",
    "function": "T::f",
    "path": logic_path,
    "site": "p::T::f#" + logic_path,
    "declaration": declaration,
  }
}

///|
test "compact and groups: one site text with two owners is two exact sites" {
  // An inherent method and a trait impl print the same `T::f`: equal site
  // text, different owning declarations. Both are declared sites, each
  // with its own occurrence; neither is a duplicate of the other.
  let method_site = cw_owned_site("if0", "p:src/p/a.mbt:5:1 T::f")
  let impl_site = cw_owned_site("if0", "p:src/p/a.mbt:8:1 T::f")
  let occurrences = [
    cw_occurrence("entry-a", "a", method_site, "src/p/a.mbt", 6, 3, 6, 9, "g"),
    cw_occurrence("entry-a", "b", impl_site, "src/p/a.mbt", 9, 3, 9, 9, "g"),
  ]
  let candidates = [
    cw_candidate("cand-1", "r", [method_site, impl_site], occurrences, []),
  ]
  let view = cw_view(candidates, Map([]), "evidence")
  let io = QueryIo::new(loader=cw_no_reads)
  let item = cw_items(cw_compact_page(view, 10, None, false, io))[0]
  assert_eq(cw_number(item, "distinct_site_count"), 2)
  let groups = view.finding_groups(
    filter=FindingFilter::none(),
    max_output_bytes=None,
  )
  let group = json_array_field(groups, "groups")[0]
  assert_eq(cw_number(group, "distinct_site_count"), 2)
  // The same owner twice is a duplicate.
  let duplicated = cw_view(
    [
      cw_candidate(
        "cand-1",
        "r",
        [method_site, method_site],
        [occurrences[0]],
        [],
      ),
    ],
    Map([]),
    "evidence",
  )
  let refused = try cw_compact_page(duplicated, 10, None, false, io) catch {
    e => "\{e}"
  } noraise {
    _ => "accepted"
  }
  assert_true(refused.contains("duplicate site"))
}

///|
test "compact and groups: two unknown-owner observations are two sites" {
  // Equal site text, no owner for either: each site names the occurrence it
  // was observed at, and the counts do not read them as one site.
  let site_of = (entry : String, node : String) => {
    let m : Map[String, Json] = Map([
      ("package", Json::string("p")),
      ("function", Json::string("T::f")),
      ("path", Json::string("if0")),
      ("site", Json::string("p::T::f#if0")),
      ("declaration", Json::null()),
    ])
    m["unresolved_occurrence"] = unresolved_json((entry, node))
    Json::object(m)
  }
  let first = site_of("entry-a", "a")
  let second = site_of("entry-b", "a")
  let occurrences = [
    cw_occurrence("entry-a", "a", first, "src/p/a.mbt", 2, 3, 2, 9, "g"),
    cw_occurrence("entry-b", "a", second, "src/p/a.mbt", 3, 3, 3, 9, "g"),
  ]
  let view = cw_view(
    [cw_candidate("cand-1", "r", [first, second], occurrences, [])],
    Map([]),
    "evidence",
  )
  let io = QueryIo::new(loader=cw_no_reads)
  let item = cw_items(cw_compact_page(view, 10, None, false, io))[0]
  assert_eq(cw_number(item, "distinct_site_count"), 2)
  let groups = view.finding_groups(
    filter=FindingFilter::none(),
    max_output_bytes=None,
  )
  let group = json_array_field(groups, "groups")[0]
  assert_eq(cw_number(group, "distinct_site_count"), 2)
}
