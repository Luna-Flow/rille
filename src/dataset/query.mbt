// Querying a stored dataset without re-running analysis: bounded findings,
// stable order, snapshot-bound cursors and bounded inspection. The view is
// pure; the executable reads the files and hands them over.

///|
pub(all) suberror DatasetError {
  InvalidJson(message~ : String)
  InvalidManifest(message~ : String)
  NotFound(id~ : String)
  InvalidCursor(message~ : String)
  StaleCursor(message~ : String)
  /// The response cannot fit the requested byte budget.
  BudgetTooSmall(message~ : String, blocked~ : String?)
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
    BudgetTooSmall(message~, ..) =>
      logger.write_string("budget too small: \{message}")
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

///|
/// The final byte check of an inspect response. A successful response never
/// exceeds the budget; one that cannot fit is an error, never a silently
/// truncated document or an oversized success.
fn check_inspect_budget(
  response : Json,
  max_output_bytes : Int32?,
  id : String,
) -> Json raise DatasetError {
  match max_output_bytes {
    None => response
    Some(budget) =>
      if serialized_length(response) <= budget {
        response
      } else {
        raise BudgetTooSmall(
          message="the inspect response does not fit max_output_bytes=" +
            budget.to_string(),
          blocked=Some(id),
        )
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
  let dataset = self.dataset_id()
  let offset = match cursor {
    Some(value) => parse_cursor(value, dataset, filter)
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
  let mut n = limit
  let remaining = total - start
  if n > remaining {
    n = remaining
  }
  // One fresh page object per attempt: an earlier attempt's cursor can
  // never leak into a later one.
  while n >= 0 {
    let page = make_page(self, selected, dataset, filter, start, n, total)
    match max_output_bytes {
      None => return page
      Some(budget) =>
        if serialized_length(page) <= budget {
          if n == 0 && start < total {
            raise BudgetTooSmall(
              message="the next candidate does not fit max_output_bytes=" +
                budget.to_string(),
              blocked=Some(candidate_id(selected[start])),
            )
          }
          return page
        }
    }
    n -= 1
  }
  raise BudgetTooSmall(
    message="no valid findings page fits max_output_bytes=" +
      max_output_bytes.unwrap_or(0).to_string(),
    blocked=None,
  )
}

///|
/// One findings page. The candidate list holds compact summaries, not the
/// whole occurrence array: full detail belongs to `inspect`.
fn make_page(
  view : DatasetView,
  selected : Array[Json],
  dataset : String,
  filter : FindingFilter,
  start : Int32,
  n : Int32,
  total : Int32,
) -> Json {
  ignore(view)
  let next = start + n
  let summaries : Array[Json] = []
  for i in start..<next {
    summaries.push(candidate_summary(selected[i]))
  }
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.findings/1")
  m["dataset"] = Json::string(dataset)
  m["total"] = Json::number(total.to_double())
  m["returned"] = Json::number(summaries.length().to_double())
  m["offset"] = Json::number(start.to_double())
  m["limit"] = Json::number(n.to_double())
  m["truncated"] = Json::boolean(next < total)
  if next < total {
    m["next_cursor"] = Json::string(make_cursor(dataset, filter, next))
  }
  m["candidates"] = Json::array(summaries)
  m["detail"] = Json::string("inspect --id <id> for occurrences and evidence")
  Json::object(m)
}

///|
/// A compact candidate summary for a findings page: identity, rule, location,
/// counts and judgment. Occurrence detail stays behind `inspect`.
fn candidate_summary(candidate : Json) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(candidate_id(candidate))
  m["rule"] = field(candidate, "rule").unwrap_or(Json::null())
  m["summary"] = field(candidate, "summary").unwrap_or(Json::null())
  m["obligation_status"] = field(candidate, "obligation_status").unwrap_or(
    Json::null(),
  )
  m["sort_key"] = Json::string(candidate_sort_key(candidate))
  m["occurrences"] = Json::number(
    array_field(candidate, "occurrences").length().to_double(),
  )
  m["packages"] = Json::array(array_field(candidate, "site_packages"))
  m["files"] = Json::array(array_field(candidate, "site_files"))
  Json::object(m)
}

///|
/// The artifacts an inspect view needs: none for `summary`, the candidate's
/// own evidence file for `evidence`, and the graphs of its occurrence entries
/// for `graph`. Unrelated payloads are never in the plan.
pub fn DatasetView::inspect_plan(
  self : DatasetView,
  id~ : String,
  view~ : String,
) -> Array[String] raise DatasetError {
  let candidate = match find_candidate(self.candidates, id) {
    Some(candidate) => candidate
    None => raise NotFound(id~)
  }
  let paths : Array[String] = []
  match view {
    "summary" => ()
    "evidence" => {
      let digest = strip_candidate_prefix(id)
      paths.push("evidence/" + digest + ".jsonl")
    }
    "graph" => {
      let entry_paths = self.entry_graph_paths()
      let seen : Map[String, Unit] = Map([])
      for occurrence in array_field(candidate, "occurrences") {
        let entry_id = entry_id_of(
          field(occurrence, "entry").unwrap_or(Json::null()),
        )
        match entry_paths.get(entry_id) {
          Some(path) =>
            if !seen.contains(path) {
              seen[path] = ()
              paths.push(path)
            }
          None => ()
        }
      }
    }
    other => raise InvalidJson(message="unknown inspect view `" + other + "`")
  }
  paths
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
/// The `entry_id` of a serialized entry reference. A missing or mistyped
/// identity is an error, never an empty-string lookup key.
fn entry_id_of(entry : Json) -> String raise DatasetError {
  let map = match entry {
    Json::Object(map) => map
    _ => raise InvalidManifest(message="an entry reference is not an object")
  }
  match map.get("entry_id") {
    Some(Json::String(value)) => value
    _ => raise InvalidManifest(message="an entry reference has no entry_id")
  }
}

///|
/// Entry id to graph artifact path, built once from the entry records. Two
/// entries never share a lookup key, and a duplicate entry id is an error.
fn DatasetView::entry_graph_paths(
  self : DatasetView,
) -> Map[String, String] raise DatasetError {
  let out : Map[String, String] = Map([])
  for entry_json in self.entries {
    let map = match entry_json {
      Json::Object(map) => map
      _ => raise InvalidManifest(message="an entry record is not an object")
    }
    let entry_ref = match map.get("entry") {
      Some(value) => value
      None => raise InvalidManifest(message="an entry record has no entry")
    }
    let entry_id = entry_id_of(entry_ref)
    match map.get("graph") {
      Some(Json::String(path)) => {
        if out.contains(entry_id) {
          raise InvalidManifest(message="duplicate entry id \{entry_id}")
        }
        out[entry_id] = path
      }
      _ => ()
    }
  }
  out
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
      let entry_graphs = self.entry_graph_paths()
      let mut remaining = max_nodes
      let mut truncated = false
      for occurrence in occurrences {
        let node = string_field(occurrence, "node").unwrap_or("")
        let entry = field(occurrence, "entry").unwrap_or(Json::null())
        let entry_text = entry_id_of(entry)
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
  check_inspect_budget(Json::object(m), max_output_bytes, id)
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
