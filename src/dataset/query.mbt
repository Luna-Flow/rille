// Querying a stored dataset without re-running analysis: bounded findings,
// stable order, snapshot-bound cursors and bounded inspection. The view is
// pure; the executable reads the files and hands them over.

///|
pub suberror DatasetError {
  InvalidJson(message~ : String)
  InvalidManifest(message~ : String)
  NotFound(id~ : String)
  InvalidCursor(message~ : String)
  StaleCursor(message~ : String)
}

///|
fn serialized_length(json : Json) -> Int32 {
  @utf8.encode(json.stringify()).length() + 1
}

///|
pub impl Show for DatasetError with fn output(self, logger) {
  match self {
    InvalidJson(message~) => logger.write_string("invalid JSON: \{message}")
    InvalidManifest(message~) =>
      logger.write_string("invalid manifest: \{message}")
    NotFound(id~) => logger.write_string("no candidate \{id}")
    InvalidCursor(message~) => logger.write_string("invalid cursor: \{message}")
    StaleCursor(message~) => logger.write_string("stale cursor: \{message}")
  }
}

///|
/// Parses JSON text, translating the parser error.
pub fn parse_json(text : String) -> Json raise DatasetError {
  @json.parse(text) catch {
    e => raise InvalidJson(message="\{e}")
  }
}

///|
/// Parses JSON Lines, ignoring only a final empty line.
pub fn parse_jsonl(text : String) -> Array[Json] raise DatasetError {
  let out : Array[Json] = []
  for line in text.split("\n") {
    let trimmed = line.trim()
    if trimmed == "" {
      continue
    }
    out.push(parse_json(trimmed.to_owned()))
  }
  out
}

///|
fn field(json : Json, key : String) -> Json? {
  match json {
    Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn string_field(json : Json, key : String) -> String? {
  match field(json, key) {
    Some(Json::String(value)) => Some(value)
    _ => None
  }
}

///|

///|

///|
fn str_field(json : Json, key : String) -> String? {
  string_field(json, key)
}

///|
fn int_field(json : Json, key : String) -> Int32? {
  match field(json, key) {
    Some(Json::Number(value, ..)) => Some(value.to_int())
    _ => None
  }
}

///|
fn array_field(json : Json, key : String) -> Array[Json] {
  match field(json, key) {
    Some(Json::Array(items)) => items
    _ => []
  }
}

///|
/// A stored dataset, already parsed into records. Graphs and evidence stay
/// as text until an inspect view asks for one.
pub struct DatasetView {
  manifest : Json
  entries : Array[Json]
  candidates : Array[Json]
  diagnostics : Array[Json]
  statistics : Json
  evidence : Map[String, String]
  graphs : Map[String, String]
}

///|
pub fn DatasetView::new(
  manifest~ : Json,
  entries~ : Array[Json],
  candidates~ : Array[Json],
  diagnostics~ : Array[Json],
  statistics~ : Json,
  evidence~ : Map[String, String],
  graphs~ : Map[String, String],
) -> DatasetView {
  {
    manifest,
    entries: entries.copy(),
    candidates: candidates.copy(),
    diagnostics: diagnostics.copy(),
    statistics,
    evidence,
    graphs,
  }
}

///|
pub fn DatasetView::manifest(self : DatasetView) -> Json {
  self.manifest
}

///|
pub fn DatasetView::candidates(self : DatasetView) -> Array[Json] {
  self.candidates.copy()
}

///|
pub fn DatasetView::entries(self : DatasetView) -> Array[Json] {
  self.entries.copy()
}

///|
pub fn DatasetView::diagnostics(self : DatasetView) -> Array[Json] {
  self.diagnostics.copy()
}

///|
pub fn DatasetView::statistics(self : DatasetView) -> Json {
  self.statistics
}

///|
/// The snapshot id the cursor must name.
pub fn DatasetView::snapshot_id(
  self : DatasetView,
) -> String raise DatasetError {
  let snapshot = match field(self.manifest, "snapshot") {
    Some(snapshot) => snapshot
    None => raise InvalidManifest(message="missing snapshot")
  }
  match string_field(snapshot, "id") {
    Some(id) => id
    None => raise InvalidManifest(message="snapshot has no id")
  }
}

///|
/// The dataset identity a cursor is bound to.
pub fn DatasetView::dataset_id(self : DatasetView) -> String raise DatasetError {
  match string_field(self.manifest, "dataset_id") {
    Some(id) => id
    None => raise InvalidManifest(message="manifest has no dataset_id")
  }
}

///|
/// The filters a findings query applies. An absent filter matches all.
pub struct FindingFilter {
  rule : String?
  package_path : String?
  file : String?
}

///|
pub fn FindingFilter::new(
  rule~ : String?,
  package_path~ : String?,
  file~ : String?,
) -> FindingFilter {
  { rule, package_path, file, }
}

///|
pub fn FindingFilter::none() -> FindingFilter {
  { rule: None, package_path: None, file: None, }
}

///|
fn filter_digest(filter : FindingFilter) -> String {
  let buffer = StringBuilder()
  for value in [filter.rule, filter.package_path, filter.file] {
    match value {
      Some(text) => {
        buffer.write_string(text.length().to_string())
        buffer.write_char(':')
        buffer.write_string(text)
      }
      None => buffer.write_char('-')
    }
    buffer.write_char('\n')
  }
  @inventory.digest_text(buffer.to_string())
}

///|
fn candidate_matches(candidate : Json, filter : FindingFilter) -> Bool {
  match filter.rule {
    Some(rule) =>
      if string_field(candidate, "rule") != Some(rule) {
        return false
      }
    None => ()
  }
  if filter.package_path is Some(pkg) {
    let packages = array_field(candidate, "site_packages")
    if !packages.iter().any(p => p is Json::String(value) && value == pkg) {
      return false
    }
  }
  if filter.file is Some(file) {
    let files = array_field(candidate, "site_files")
    if !files.iter().any(f => f is Json::String(value) && value == file) {
      return false
    }
  }
  true
}

///|
fn candidate_id(candidate : Json) -> String {
  string_field(candidate, "id").unwrap_or("")
}

///|
fn candidate_sort_key(candidate : Json) -> String {
  string_field(candidate, "sort_key").unwrap_or("")
}

///|
fn parse_cursor(
  cursor : String,
  snapshot : String,
  filter : FindingFilter,
) -> Int32 raise DatasetError {
  let parts = cursor.split(":").collect()
  match parts {
    [version, cursor_snapshot, cursor_filter, offset] => {
      if version != "v1" {
        raise InvalidCursor(message="unknown cursor version \{version}")
      }
      if cursor_snapshot != snapshot {
        raise StaleCursor(
          message="the cursor was made from \{cursor_snapshot}, the dataset is \{snapshot}",
        )
      }
      if cursor_filter != filter_digest(filter) {
        raise StaleCursor(message="the cursor was made with different filters")
      }
      match parse_offset(offset) {
        Some(value) if value >= 0 => value
        _ => raise InvalidCursor(message="bad offset \{offset}")
      }
    }
    _ => raise InvalidCursor(message="expected v1:<snapshot>:<filter>:<offset>")
  }
}

///|
fn make_cursor(
  snapshot : String,
  filter : FindingFilter,
  offset : Int32,
) -> String {
  "v1:\{snapshot}:\{filter_digest(filter)}:\{offset}"
}

///|
fn truncate_to_bytes(
  document : Json,
  max_output_bytes : Int32?,
  list_key : String,
) -> Json {
  match max_output_bytes {
    None => document
    Some(limit) if limit <= 0 => document
    Some(limit) => {
      let mut current = document
      let mut dropped = 0
      while serialized_length(current) > limit {
        let items = array_field(current, list_key)
        if items.length() == 0 {
          let error : Map[String, Json] = Map([])
          error["schema"] = field(current, "schema").unwrap_or(Json::null())
          error["truncated"] = Json::boolean(true)
          error["error"] = Json::string(
            "the response cannot fit max_output_bytes",
          )
          error["max_output_bytes"] = Json::number(limit.to_double())
          error["recovery"] = Json::string(
            "increase --max-output-bytes or use --view summary/evidence",
          )
          return Json::object(error)
        }
        let kept = items.copy()
        ignore(kept.pop())
        dropped += 1
        current = match current {
          Json::Object(map) => {
            map[list_key] = Json::array(kept)
            map["truncated"] = Json::boolean(true)
            map["omitted_for_bytes"] = Json::number(dropped.to_double())
            map["recovery"] = Json::string(
              "increase --max-output-bytes or inspect a specific occurrence",
            )
            Json::object(map)
          }
          other => other
        }
      }
      current
    }
  }
}

///|
/// A bounded findings query. The order is the candidate's stable sort key,
/// then its id; the cursor is tied to the snapshot and the filters.
pub fn DatasetView::findings(
  self : DatasetView,
  filter~ : FindingFilter,
  limit~ : Int32,
  cursor~ : String?,
  max_output_bytes~ : Int32?,
) -> Json raise DatasetError {
  let snapshot = self.snapshot_id()
  let dataset = self.dataset_id()
  let offset = match cursor {
    Some(cursor) => parse_cursor(cursor, dataset, filter)
    None => 0
  }
  let selected = self.candidates.filter(c => candidate_matches(c, filter))
  selected.sort_by((a, b) => {
    let c = candidate_sort_key(a).compare(candidate_sort_key(b))
    if c != 0 {
      return c
    }
    candidate_id(a).compare(candidate_id(b))
  })
  let total = selected.length()
  let start = if offset > total { total } else { offset }
  let end = if start + limit > total { total } else { start + limit }
  let page : Array[Json] = []
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.findings/1")
  m["snapshot"] = Json::string(snapshot)
  m["dataset"] = Json::string(dataset)
  m["total"] = Json::number(total.to_double())
  m["returned"] = Json::number(0)
  m["offset"] = Json::number(start.to_double())
  m["limit"] = Json::number(limit.to_double())
  m["filter"] = Json::object(
    Map([
      ("rule", filter.rule.map(Json::string).unwrap_or(Json::null())),
      ("package", filter.package_path.map(Json::string).unwrap_or(Json::null())),
      ("file", filter.file.map(Json::string).unwrap_or(Json::null())),
    ]),
  )
  m["candidates"] = Json::array(page)
  let mut next = start
  for i in start..<end {
    page.push(selected[i])
    next = i + 1
    m["returned"] = Json::number(page.length().to_double())
    m["candidates"] = Json::array(page)
    m["truncated"] = Json::boolean(next < total)
    if next < total {
      m["next_cursor"] = Json::string(make_cursor(dataset, filter, next))
    } else {
      ignore(m.remove("next_cursor"))
    }
    match max_output_bytes {
      Some(budget) =>
        if serialized_length(Json::object(m)) > budget {
          ignore(page.pop())
          next = i
          m["returned"] = Json::number(page.length().to_double())
          m["candidates"] = Json::array(page)
          if page.length() == 0 {
            let blocked : Map[String, Json] = Map([])
            blocked["schema"] = Json::string("rille.findings/1")
            blocked["snapshot"] = Json::string(snapshot)
            blocked["total"] = Json::number(total.to_double())
            blocked["offset"] = Json::number(start.to_double())
            blocked["returned"] = Json::number(0)
            blocked["truncated"] = Json::boolean(true)
            blocked["error"] = Json::string(
              "the next candidate does not fit max_output_bytes",
            )
            blocked["blocked_candidate"] = Json::string(
              candidate_id(selected[i]),
            )
            blocked["recovery"] = Json::string(
              "increase --max-output-bytes or use inspect --id " +
              candidate_id(selected[i]),
            )
            blocked["max_output_bytes"] = Json::number(budget.to_double())
            let blocked_doc = Json::object(blocked)
            if serialized_length(blocked_doc) <= budget {
              return blocked_doc
            }
            let minimal : Map[String, Json] = Map([])
            minimal["schema"] = Json::string("rille.findings/1")
            minimal["truncated"] = Json::boolean(true)
            minimal["error"] = Json::string("max_output_bytes_too_small")
            return Json::object(minimal)
          }
          m["truncated"] = Json::boolean(true)
          m["next_cursor"] = Json::string(make_cursor(dataset, filter, next))
          break
        }
      None => ()
    }
  }
  if next < total {
    m["truncated"] = Json::boolean(true)
    m["next_cursor"] = Json::string(make_cursor(dataset, filter, next))
  } else {
    m["truncated"] = Json::boolean(false)
    ignore(m.remove("next_cursor"))
  }
  Json::object(m)
}

///|
fn strip_candidate_prefix(id : String) -> String {
  if id.has_prefix("cand-") {
    id.clamped_view(start=5).to_owned()
  } else {
    id
  }
}

///|
fn find_candidate(candidates : Array[Json], id : String) -> Json? {
  for candidate in candidates {
    if candidate_id(candidate) == id {
      return Some(candidate)
    }
  }
  None
}

///|
fn graph_excerpt(graph : Json, node_id : String, max_nodes : Int32) -> Json {
  let nodes = array_field(graph, "nodes")
  let by_id : Map[String, Json] = Map([])
  for node in nodes {
    match string_field(node, "id") {
      Some(id) => by_id[id] = node
      None => ()
    }
  }
  let included : Array[Json] = []
  let seen : Map[String, Unit] = Map([])
  let queue : Array[String] = [node_id]
  let mut head = 0
  let mut truncated = false
  while head < queue.length() {
    if included.length() >= max_nodes {
      truncated = true
      break
    }
    let current = queue[head]
    head += 1
    if seen.contains(current) {
      continue
    }
    seen[current] = ()
    match by_id.get(current) {
      None => ()
      Some(node) => {
        included.push(node)
        for edge in array_field(node, "edges") {
          match string_field(edge, "to") {
            Some(to) => queue.push(to)
            None => ()
          }
        }
      }
    }
  }
  let included_ids : Map[String, Unit] = Map([])
  for node in included {
    match string_field(node, "id") {
      Some(id) => included_ids[id] = ()
      None => ()
    }
  }
  let filtered : Array[Json] = []
  for node in included {
    match node {
      Json::Object(map) => {
        // Copy every field into a new map and replace only `edges`. The input
        // object and any map shared with it are never modified: an excerpt
        // must not rewrite the graph it was derived from.
        let copy : Map[String, Json] = Map([])
        for pair in map {
          copy[pair.0] = pair.1
        }
        let edges = array_field(node, "edges").filter(edge => {
          match string_field(edge, "to") {
            Some(to) => included_ids.contains(to)
            None => false
          }
        })
        copy["edges"] = Json::array(edges)
        filtered.push(Json::object(copy))
      }
      other => filtered.push(other)
    }
  }
  let m : Map[String, Json] = Map([])
  m["root"] = Json::string(node_id)
  m["nodes"] = Json::array(filtered)
  m["truncated"] = Json::boolean(truncated || head < queue.length())
  m["max_nodes"] = Json::number(max_nodes.to_double())
  // What the excerpt left out, so a reader can ask for more.
  m["omitted_nodes"] = Json::number(
    (nodes.length() - filtered.length()).to_double(),
  )
  Json::object(m)
}

///|
/// `inspect`: one candidate, its evidence, or a bounded local graph excerpt.
/// `view` is `summary`, `evidence` or `graph`.
pub fn DatasetView::inspect(
  self : DatasetView,
  id~ : String,
  view~ : String,
  max_nodes~ : Int32,
  max_output_bytes~ : Int32?,
) -> Json raise DatasetError {
  let candidate = match find_candidate(self.candidates, id) {
    Some(candidate) => candidate
    None => raise NotFound(id~)
  }
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.inspect/1")
  m["snapshot"] = Json::string(self.snapshot_id())
  m["dataset"] = Json::string(self.dataset_id())
  m["candidate"] = candidate
  match view {
    "summary" => ()
    "evidence" => {
      let digest = strip_candidate_prefix(id)
      let text = self.evidence
        .get("evidence/" + digest + ".jsonl")
        .unwrap_or("")
      let records = parse_jsonl(text)
      m["evidence"] = Json::array(records)
    }
    "graph" => {
      let excerpts : Array[Json] = []
      let occurrences = array_field(candidate, "occurrences")
      let entry_graphs : Map[String, String] = Map([])
      for entry_json in self.entries {
        let entry_ref = field(entry_json, "entry").unwrap_or(Json::null())
        let entry_text = string_field(entry_ref, "entry").unwrap_or("")
        match string_field(entry_json, "graph") {
          Some(path) => entry_graphs[entry_text] = path
          None => ()
        }
      }
      let mut remaining = max_nodes
      let mut truncated = false
      for occurrence in occurrences {
        let node = string_field(occurrence, "node").unwrap_or("")
        let entry = field(occurrence, "entry").unwrap_or(Json::null())
        let entry_text = string_field(entry, "entry").unwrap_or("")
        let mut excerpt : Json = Json::null()
        if remaining <= 0 {
          truncated = true
          let error : Map[String, Json] = Map([])
          error["truncated"] = Json::boolean(true)
          error["error"] = Json::string("node_budget_exhausted")
          error["recovery"] = Json::string(
            "increase --max-nodes or inspect another occurrence",
          )
          excerpt = Json::object(error)
        } else {
          match entry_graphs.get(entry_text) {
            Some(path) =>
              match self.graphs.get(path) {
                Some(text) => {
                  let graph = parse_json(text)
                  excerpt = graph_excerpt(graph, node, remaining)
                  let used = array_field(excerpt, "nodes").length()
                  remaining -= used
                  if field(excerpt, "truncated") == Some(Json::boolean(true)) {
                    truncated = true
                  }
                }
                None => {
                  truncated = true
                  let error : Map[String, Json] = Map([])
                  error["truncated"] = Json::boolean(true)
                  error["error"] = Json::string("graph_artifact_missing")
                  error["path"] = Json::string(path)
                  excerpt = Json::object(error)
                }
              }
            None => {
              truncated = true
              let error : Map[String, Json] = Map([])
              error["truncated"] = Json::boolean(true)
              error["error"] = Json::string("entry_has_no_graph_artifact")
              excerpt = Json::object(error)
            }
          }
        }
        let item : Map[String, Json] = Map([])
        item["entry"] = entry
        item["node"] = Json::string(node)
        item["graph"] = excerpt
        excerpts.push(Json::object(item))
      }
      m["graphs"] = Json::array(excerpts)
      m["max_nodes"] = Json::number(max_nodes.to_double())
      if truncated {
        m["truncated"] = Json::boolean(true)
        m["recovery"] = Json::string(
          "increase --max-nodes or inspect a different occurrence",
        )
      } else {
        m["truncated"] = Json::boolean(false)
      }
    }
    _ =>
      raise InvalidCursor(
        message="unknown inspect view `\{view}` (summary, evidence, graph)",
      )
  }
  truncate_to_bytes(Json::object(m), max_output_bytes, "graphs")
}

///|
fn parse_offset(text : StringView) -> Int32? {
  if text.length() == 0 {
    return None
  }
  let mut value = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }
  Some(value)
}

///|
/// Validates schema, identities, references, counts and evidence ownership.
/// An empty array means the dataset is internally consistent. `full` also
/// checks entries and graph references.
pub fn DatasetView::validate(self : DatasetView, full~ : Bool) -> Array[String] {
  let errors : Array[String] = []
  if str_field(self.manifest, "schema") != Some("rille.analysis/1") {
    errors.push("manifest schema is not rille.analysis/1")
  }
  let dataset_id = match str_field(self.manifest, "dataset_id") {
    Some(id) => id
    None => {
      errors.push("manifest has no dataset_id")
      ""
    }
  }
  let snapshot = field(self.manifest, "snapshot").unwrap_or(Json::null())
  let snapshot_id = str_field(snapshot, "id").unwrap_or("")
  let configuration = field(self.manifest, "analysis_configuration").unwrap_or(
    Json::null(),
  )
  let configuration_id = str_field(configuration, "id").unwrap_or("")
  let expected = "dataset-" +
    @inventory.digest_text(snapshot_id + "|" + configuration_id)
  if dataset_id != expected {
    errors.push("dataset_id does not match source and configuration identities")
  }
  let candidate_ids : Map[String, Unit] = Map([])
  let candidate_snapshot : Map[String, String] = Map([])
  for candidate in self.candidates {
    let id = candidate_id(candidate)
    if candidate_ids.contains(id) {
      errors.push("duplicate candidate id " + id)
    }
    candidate_ids[id] = ()
    let snap = str_field(candidate, "snapshot").unwrap_or("")
    candidate_snapshot[id] = snap
    if snap != snapshot_id {
      errors.push("candidate " + id + " belongs to another snapshot")
    }
    let transformation = field(candidate, "transformation").unwrap_or(
      Json::null(),
    )
    let transformation_correctness = field(
      candidate, "transformation_correctness",
    ).unwrap_or(Json::null())
    if str_field(transformation_correctness, "judgment") == Some("proven") &&
      transformation is Json::Null {
      errors.push(
        "candidate " +
        id +
        " claims transformation correctness without a transformation",
      )
    }
  }
  let evidence_ids : Map[String, Unit] = Map([])
  for path, text in self.evidence {
    let records = parse_jsonl(text) catch {
      _ => {
        errors.push("cannot parse evidence artifact " + path)
        []
      }
    }
    for record in records {
      let id = str_field(record, "id").unwrap_or("")
      if evidence_ids.contains(id) {
        errors.push("duplicate evidence id " + id)
      }
      evidence_ids[id] = ()
      let owner = str_field(record, "candidate").unwrap_or("")
      if !candidate_ids.contains(owner) {
        errors.push("evidence " + id + " has no candidate")
      }
      if str_field(record, "dataset") != Some(dataset_id) {
        errors.push("evidence " + id + " belongs to another dataset")
      }
    }
  }
  let counts = field(self.manifest, "record_counts").unwrap_or(Json::null())
  if int_field(counts, "candidates") != Some(self.candidates.length()) {
    errors.push("record_counts.candidates does not match candidates")
  }
  if full {
    if int_field(counts, "entries") != Some(self.entries.length()) {
      errors.push("record_counts.entries does not match entries")
    }
    let entry_ids : Map[String, Unit] = Map([])
    for entry in self.entries {
      let entry_ref = field(entry, "entry").unwrap_or(Json::null())
      let id = str_field(entry_ref, "entry").unwrap_or("")
      if entry_ids.contains(id) {
        errors.push("duplicate entry " + id)
      }
      entry_ids[id] = ()
      match str_field(entry, "graph") {
        Some(path) =>
          if !self.graphs.contains(path) {
            errors.push("entry " + id + " references missing graph " + path)
          }
        None => ()
      }
    }
  }
  let statistics = field(self.manifest, "statistics").unwrap_or(Json::null())
  if int_field(statistics, "deduplicated_candidates") !=
    Some(self.candidates.length()) {
    errors.push("statistics candidate count does not match records")
  }
  errors
}
