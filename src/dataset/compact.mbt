// Compact, grouped and batched views over a stored dataset (v0.0.5).
//
// The persisted `rille.analysis/2` records are unchanged: everything here is a
// projection derived from the candidate and evidence records a query selects.
// IO stays outside: a caller hands in a `QueryIo` whose loader reads exactly
// the artifacts the query plans, and every read is cached for the invocation.

///|
/// The one IO a query may perform, with a per-invocation cache. A test loader
/// counts the reads; the executable's loader reads one verified artifact.
pub struct QueryIo {
  loader : (String) -> String raise DatasetError
  cache : Map[String, String]
  mut reads : Int32
}

///|
pub fn QueryIo::new(loader~ : (String) -> String raise DatasetError) -> QueryIo {
  { loader, cache: Map([]), reads: 0, }
}

///|
/// A loader that reads nothing: the metadata-only path.
pub fn QueryIo::none() -> QueryIo {
  QueryIo::new(loader=path => {
    raise InvalidJson(message="no artifact may be read while planning \{path}")
  })
}

///|
/// The value at `key`, or JSON null when it is absent.
fn at(json : Json, key : String) -> Json {
  json_field(json, key).unwrap_or(Json::null())
}

///|
/// Reads one artifact through the loader, once per invocation.
pub fn QueryIo::read(
  self : QueryIo,
  path : String,
) -> String raise DatasetError {
  match self.cache.get(path) {
    Some(text) => text
    None => {
      let text = (self.loader)(path)
      self.reads = self.reads + 1
      self.cache[path] = text
      text
    }
  }
}

///|
/// How many artifacts this invocation read from the loader.
pub fn QueryIo::reads(self : QueryIo) -> Int32 {
  self.reads
}

///|
fn require_string(
  json : Json,
  key : String,
  what : String,
) -> String raise DatasetError {
  match json_field(json, key) {
    Some(Json::String(text)) => text
    Some(_) => raise InvalidJson(message="\{what}: \{key} is not a string")
    None => raise InvalidJson(message="\{what}: \{key} is missing")
  }
}

///|
/// A required array field: present and typed, possibly empty. A missing or
/// mistyped array is a dataset error, never silently empty.
fn require_array(
  json : Json,
  key : String,
  what : String,
) -> Array[Json] raise DatasetError {
  match json_field(json, key) {
    Some(Json::Array(items)) => items
    Some(Json::Null) =>
      raise InvalidJson(message="\{what}: \{key} is null, not an array")
    Some(_) => raise InvalidJson(message="\{what}: \{key} is not an array")
    None => raise InvalidJson(message="\{what}: \{key} is missing")
  }
}

///|
fn require_int(json : Json, what : String) -> Int32 raise DatasetError {
  match json {
    Json::Number(value, ..) => {
      let rounded = value.to_int()
      if rounded.to_double() != value || rounded < 0 {
        raise InvalidJson(message="\{what} is not a non-negative integer")
      }
      rounded
    }
    _ => raise InvalidJson(message="\{what} is not a number")
  }
}

///|
fn require_bool(
  json : Json,
  key : String,
  what : String,
) -> Bool raise DatasetError {
  match json_field(json, key) {
    Some(Json::True) => true
    Some(Json::False) => false
    Some(_) => raise InvalidJson(message="\{what}: \{key} is not a boolean")
    None => raise InvalidJson(message="\{what}: \{key} is missing")
  }
}

///|
/// The `[line, column]` pair of a span endpoint.
fn coords(json : Json, what : String) -> (Int32, Int32) raise DatasetError {
  match json {
    Json::Array(items) =>
      if items.length() != 2 {
        raise InvalidJson(message="\{what} is not a [line, column] pair")
      } else {
        (require_int(items[0], what), require_int(items[1], what))
      }
    _ => raise InvalidJson(message="\{what} is not a [line, column] pair")
  }
}

///|
/// A span, parsed strictly: a missing or mistyped coordinate is a dataset
/// error, never a guessed zero.
priv struct Span {
  file : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}

///|
fn span_of(json : Json, what : String) -> Span raise DatasetError {
  let file = require_string(json, "file", what)
  let (start_line, start_col) = coords(at(json, "start"), what + " start")
  let (end_line, end_col) = coords(at(json, "end"), what + " end")
  if start_line > end_line || (start_line == end_line && start_col > end_col) {
    raise InvalidJson(message="\{what} is reversed")
  }
  { file, start_line, start_col, end_line, end_col, }
}

///|
/// One occurrence, projected: its first-site ordering key and the exact
/// location a reader needs.
priv struct Occurrence {
  file : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
  site : String
  entry_id : String
  node : String
}

///|
/// Whether occurrence `a` sorts before `b` by the deterministic numeric tuple
/// (file, start line, start column, end line, end column, site, entry, node).
fn occurrence_less(a : Occurrence, b : Occurrence) -> Bool {
  let by_file = a.file.compare(b.file)
  if by_file != 0 {
    return by_file < 0
  }
  if a.start_line != b.start_line {
    return a.start_line < b.start_line
  }
  if a.start_col != b.start_col {
    return a.start_col < b.start_col
  }
  if a.end_line != b.end_line {
    return a.end_line < b.end_line
  }
  if a.end_col != b.end_col {
    return a.end_col < b.end_col
  }
  let by_site = a.site.compare(b.site)
  if by_site != 0 {
    return by_site < 0
  }
  let by_entry = a.entry_id.compare(b.entry_id)
  if by_entry != 0 {
    return by_entry < 0
  }
  a.node.compare(b.node) < 0
}

///|
/// The projection of one candidate record. Nothing here is confidence: the
/// counts and the work hint are derived from what the record declares.
priv struct Compact {
  id : String
  rule : String
  summary : String
  first_site : Occurrence?
  distinct_sites : Int32
  occurrence_count : Int32
  packages : Array[String]
  files : Array[String]
  evidence_ids : Array[String]
  obligation : Json
  transformation : Json
}

///|
fn sorted_unique(values : Array[String]) -> Array[String] {
  let seen : Map[String, Unit] = Map([])
  let out : Array[String] = []
  for value in values {
    if !seen.contains(value) {
      seen[value] = ()
      out.push(value)
    }
  }
  out.sort()
  out
}

///|
/// The exact identity of a serialized site: its text and its owning
/// declaration (or none), each length-prefixed so the encoding is injective.
fn exact_site_key(site : Json, text : String) -> String raise DatasetError {
  let declaration = match json_field(site, "declaration") {
    Some(Json::String(reference)) => "some:" + frame_atom(reference)
    _ => "none"
  }
  // A site of unknown owner is its own site: its occurrence is part of it.
  let unresolved = match decode_unresolved(site) {
    Ok(Some((entry, node))) =>
      "unresolved:" + frame_atom(entry) + frame_atom(node)
    Ok(None) => ""
    Err(_) => raise InvalidJson(message="malformed unresolved occurrence")
  }
  frame_atom(text) + declaration + unresolved
}

///|
fn frame_atom(text : String) -> String {
  text.length().to_string() + ":" + text
}

///|
fn compact_of(
  view : DatasetView,
  candidate : Json,
) -> Compact raise DatasetError {
  let id = require_string(candidate, "id", "a candidate")
  let what = "candidate \{id}"
  // The relation full validation checks, checked here too, so a listing
  // never reads an owner or an occurrence that the dataset contradicts.
  match unresolved_relation_errors(candidate) {
    [problem, ..] => raise InvalidJson(message="\{what}: \{problem}")
    [] => ()
  }
  let rule = require_string(candidate, "rule", what)
  let summary = require_string(candidate, "summary", what)
  let module_name = view.module_name()
  // The declared sites, by exact identity: the site text and its owning
  // declaration. Two exact sites can share a site text.
  let declared : Map[String, Unit] = Map([])
  let packages : Array[String] = []
  for site in require_array(candidate, "sites", what) {
    let text = require_string(site, "site", what + " site")
    let key = exact_site_key(site, text)
    if declared.contains(key) {
      raise InvalidJson(message="\{what}: duplicate site \{text}")
    }
    declared[key] = ()
    let package_path = require_string(site, "package", what + " site")
    packages.push(
      if package_path == "" {
        module_name
      } else {
        module_name + "/" + package_path
      },
    )
  }
  let occurrences = require_array(candidate, "occurrences", what)
  let files : Array[String] = []
  let mut first : Occurrence? = None
  for occurrence in occurrences {
    let span = span_of(at(occurrence, "span"), what + " occurrence span")
    let site_json = json_field(occurrence, "site").unwrap_or(Json::null())
    let site = require_string(site_json, "site", what + " occurrence site")
    if !declared.contains(exact_site_key(site_json, site)) {
      raise InvalidJson(
        message="\{what}: occurrence site \{site} is not a declared site",
      )
    }
    let entry = json_field(occurrence, "entry").unwrap_or(Json::null())
    let entry_id = require_string(entry, "entry_id", what + " occurrence entry")
    let node = require_string(occurrence, "node", what + " occurrence")
    let item : Occurrence = {
      file: span.file,
      start_line: span.start_line,
      start_col: span.start_col,
      end_line: span.end_line,
      end_col: span.end_col,
      site,
      entry_id,
      node,
    }
    files.push(span.file)
    match first {
      None => first = Some(item)
      Some(current) => if occurrence_less(item, current) { first = Some(item) }
    }
  }
  let evidence_ids : Array[String] = []
  for value in require_array(candidate, "evidence_ids", what) {
    evidence_ids.push(require_string_of(value, what + " evidence id"))
  }
  let result : Compact = {
    id,
    rule,
    summary,
    first_site: first,
    distinct_sites: declared.length(),
    occurrence_count: occurrences.length(),
    packages: sorted_unique(packages),
    files: sorted_unique(files),
    evidence_ids: sorted_unique(evidence_ids),
    obligation: judgment_reason(at(candidate, "obligation_status")),
    transformation: judgment_reason(at(candidate, "transformation_correctness")),
  }
  result
}

///|
fn require_string_of(json : Json, what : String) -> String raise DatasetError {
  match json {
    Json::String(text) =>
      if text == "" {
        raise InvalidJson(message="\{what} is empty")
      } else {
        text
      }
    _ => raise InvalidJson(message="\{what} is not a string")
  }
}

///|
/// `{judgment, reason}`: the two fields a compact page reports. A proven
/// judgment carries its verification as the reason; no judgment is renamed
/// and no confidence is invented.
fn judgment_reason(json : Json) -> Json raise DatasetError {
  let judgment = match json_field(json, "judgment") {
    Some(Json::String(text)) => text
    _ => raise InvalidJson(message="a judgment has no judgment field")
  }
  let reason = match json_field(json, "reason") {
    Some(Json::String(text)) => text
    _ =>
      match json_field(json, "verification") {
        Some(Json::String(text)) => text
        _ => ""
      }
  }
  let m : Map[String, Json] = Map([])
  m["judgment"] = Json::string(judgment)
  m["reason"] = Json::string(reason)
  Json::object(m)
}

///|
/// The work hint of a compact record: a deterministic pointer, never a
/// confidence score.
fn next_action(compact : Compact) -> String {
  if compact.evidence_ids.length() > 0 {
    "inspect_evidence"
  } else if compact.first_site is Some(_) {
    "read_sites"
  } else {
    "resolve_location"
  }
}

///|
fn first_site_json(first : Occurrence) -> Json {
  let m : Map[String, Json] = Map([])
  m["site"] = Json::string(first.site)
  m["file"] = Json::string(first.file)
  m["start"] = Json::array([
    Json::number(first.start_line.to_double()),
    Json::number(first.start_col.to_double()),
  ])
  m["end"] = Json::array([
    Json::number(first.end_line.to_double()),
    Json::number(first.end_col.to_double()),
  ])
  m["entry_id"] = Json::string(first.entry_id)
  m["node"] = Json::string(first.node)
  Json::object(m)
}

///|
/// One compact candidate object, with the evidence summary the caller asked
/// for (`None` leaves it null).
fn compact_json(compact : Compact, evidence_summary : Json?) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(compact.id)
  m["rule"] = Json::string(compact.rule)
  m["summary"] = Json::string(compact.summary)
  match compact.first_site {
    Some(first) => m["first_site"] = first_site_json(first)
    None => m["first_site"] = Json::null()
  }
  m["distinct_site_count"] = Json::number(compact.distinct_sites.to_double())
  m["occurrence_count"] = Json::number(compact.occurrence_count.to_double())
  m["packages"] = Json::array(compact.packages.map(Json::string))
  m["files"] = Json::array(compact.files.map(Json::string))
  m["evidence_count"] = Json::number(compact.evidence_ids.length().to_double())
  m["obligation_status"] = compact.obligation
  m["transformation_correctness"] = compact.transformation
  match evidence_summary {
    Some(summary) => m["evidence_summary"] = summary
    None => m["evidence_summary"] = Json::null()
  }
  m["next_action"] = Json::string(next_action(compact))
  Json::object(m)
}

///|
/// The profile the dataset was produced with, from the manifest.
///
/// A `rille.analysis/2` manifest names the profile at the top level and inside
/// `analysis_configuration`; reading `configuration` alone always returned the
/// empty string, so nothing that depended on the profile — the structural
/// short-circuit of a compact evidence summary, the refusal of a rewrite plan
/// over a dataset that holds no evidence — could ever fire. `configuration` is
/// kept last for a manifest that predates that layout.
pub fn DatasetView::profile(self : DatasetView) -> String {
  match json_field(self.manifest, "profile") {
    Some(Json::String(text)) if !text.is_empty() => text
    _ =>
      match json_field(at(self.manifest, "analysis_configuration"), "profile") {
        Some(Json::String(text)) if !text.is_empty() => text
        _ =>
          match json_field(at(self.manifest, "configuration"), "profile") {
            Some(Json::String(text)) => text
            _ => ""
          }
      }
  }
}

///|
/// The semantic model version the dataset was produced with. Evidence from two
/// different model versions is not interchangeable, so a consumer that reads
/// semantic judgments has to know which model produced them.
pub fn DatasetView::semantic_model_version(self : DatasetView) -> String {
  // The manifest writes it as `analysis_configuration.semantic_model.version`.
  match
    json_field(
      at(at(self.manifest, "analysis_configuration"), "semantic_model"),
      "version",
    ) {
    Some(Json::String(text)) => text
    _ => ""
  }
}

///|
/// The module name of the source snapshot.
pub fn DatasetView::module_name(self : DatasetView) -> String {
  match json_field(at(self.manifest, "snapshot"), "module") {
    Some(Json::String(text)) => text
    _ => ""
  }
}

///|
fn evidence_model_id(record : Json) -> Json {
  match json_field(record, "model") {
    Some(model) =>
      match json_field(model, "id") {
        Some(Json::String(text)) => Json::string(text)
        _ => Json::null()
      }
    _ => Json::null()
  }
}

///|
fn evidence_judgment(record : Json) -> String {
  match json_field(at(record, "judgment"), "judgment") {
    Some(Json::String(text)) => text
    _ => ""
  }
}

///|
/// The dataset identity an evidence record of `candidate` must name.
///
/// Since 0.0.4 a record stores the analysis key of the dataset that produced
/// it, not the dataset id; `Dataset::attach_evidence` sets `dataset:
/// analysis_key`. A manifest without an analysis key falls back to the dataset
/// id, so a dataset written by another producer is still readable.
fn expected_evidence_dataset(
  view : DatasetView,
  candidate : String,
) -> String raise DatasetError {
  let dataset_id = () => {
    view.dataset_id() catch {
      e =>
        raise InvalidJson(
          message="evidence of \{candidate}: the dataset identity cannot be read: \{e}",
        )
    }
  }
  match json_field(view.manifest(), "analysis_key") {
    Some(Json::String(text)) => if text != "" { text } else { dataset_id() }
    _ => dataset_id()
  }
}

///|
/// The excerpt order: necessary refutations, necessary unknowns, other
/// refutations, other unknowns, proofs; by id within a rank.
fn excerpt_rank(record : CandidateEvidence) -> Int32 {
  let judgment = record.judgment()
  if record.necessary() && judgment == "refuted" {
    0
  } else if record.necessary() && judgment == "unknown" {
    1
  } else if judgment == "refuted" {
    2
  } else if judgment == "unknown" {
    3
  } else {
    4
  }
}

///|
fn judgment_counts(counts : Map[String, Int32]) -> Json {
  let m : Map[String, Json] = Map([])
  for key in ["proven", "refuted", "unknown"] {
    m[key] = Json::number(counts.get(key).unwrap_or(0).to_double())
  }
  Json::object(m)
}

///|
/// The bounded evidence summary of one candidate, read through the one
/// validated reader (`DatasetView::evidence_set`) and interpreted by the shared
/// semantic admission (`interpret_evidence`): a record any other consumer
/// refuses is an error here too, never a count.
///
/// It counts the raw judgments as stored and the effective ones a consumer may
/// act on, separately: a withdrawn Boolean record keeps its raw `proven` but is
/// a historical observation whose effective judgment is `unknown`, and a
/// structural observation is counted as such, never as a semantic proof. At
/// most three excerpts, each with its interpretation; no model, path or record
/// is copied whole.
fn evidence_summary_of(
  view : DatasetView,
  compact : Compact,
  io : QueryIo,
) -> Json raise DatasetError {
  let m : Map[String, Json] = Map([])
  if view.profile() == "structural" {
    m["status"] = Json::string("not_requested")
    m["raw_judgment_counts"] = Json::null()
    m["effective_judgment_counts"] = Json::null()
    m["propositions"] = Json::array([])
    m["omitted_propositions"] = Json::number(0)
    return Json::object(m)
  }
  let set = view.evidence_set(id=compact.id, io~)
  let records = set.records()
  let raw : Map[String, Int32] = Map([])
  let effective : Map[String, Int32] = Map([])
  let by_admission : Map[String, Int32] = Map([])
  let interpreted : Map[String, EvidenceInterpretation] = Map([])
  let bump = (counts : Map[String, Int32], key : String) => {
    counts[key] = counts.get(key).unwrap_or(0) + 1
  }
  for record in records {
    let interpretation = set.interpret(record)
    interpreted[record.id()] = interpretation
    bump(raw, interpretation.raw_judgment())
    bump(effective, interpretation.effective_judgment())
    bump(by_admission, interpretation.admission().text())
  }
  let count = (admission : EvidenceAdmission) => {
    Json::number(by_admission.get(admission.text()).unwrap_or(0).to_double())
  }
  let ordered = records.copy()
  ordered.sort_by((a, b) => {
    let rank = excerpt_rank(a).compare(excerpt_rank(b))
    if rank != 0 {
      return rank
    }
    a.id().compare(b.id())
  })
  let excerpts : Array[Json] = []
  for record in ordered {
    if excerpts.length() >= 3 {
      break
    }
    let interpretation = interpreted.get(record.id()).unwrap()
    let item : Map[String, Json] = Map([])
    item["id"] = Json::string(record.id())
    item["proposition"] = Json::string(record.proposition())
    item["judgment"] = Json::string(interpretation.raw_judgment())
    item["effective_judgment"] = Json::string(
      interpretation.effective_judgment(),
    )
    item["admission"] = Json::string(interpretation.admission().text())
    item["admission_reason"] = Json::string(interpretation.reason())
    item["necessary"] = Json::boolean(record.necessary())
    item["model_id"] = match record.model_id() {
      Some(id) => Json::string(id)
      None => Json::null()
    }
    item["verification_method"] = Json::string(record.verification_method())
    item["reason"] = Json::string(
      if record.judgment() == "proven" {
        ""
      } else {
        record.detail()
      },
    )
    excerpts.push(Json::object(item))
  }
  m["status"] = Json::string("available")
  m["raw_judgment_counts"] = judgment_counts(raw)
  m["effective_judgment_counts"] = judgment_counts(effective)
  m["current_semantic_count"] = count(CurrentSemantic)
  m["historical_observation_count"] = count(Historical)
  m["structural_observation_count"] = count(Structural)
  m["undecided_count"] = count(Undecided)
  m["rejected_count"] = count(Rejected)
  m["propositions"] = Json::array(excerpts)
  m["omitted_propositions"] = Json::number(
    (ordered.length() - excerpts.length()).to_double(),
  )
  Json::object(m)
}

///|
/// v2 cursors: bound to the dataset, the canonical filter digest, the format
/// and the presence of evidence, so a compact cursor is never read as a legacy
/// one and vice versa.
fn parse_compact_cursor(
  cursor : String,
  dataset : String,
  filter : FindingFilter,
  with_evidence : Bool,
) -> Int32 raise DatasetError {
  let parts = cursor.split(":").collect()
  match parts {
    [
      version,
      cursor_dataset,
      cursor_filter,
      cursor_format,
      cursor_evidence,
      offset,
    ] => {
      if version != "v2" {
        raise InvalidCursor(message="unknown cursor version \{version}")
      }
      if cursor_format != "compact" {
        raise StaleCursor(message="the cursor was made for another format")
      }
      if cursor_evidence != (if with_evidence { "1" } else { "0" }) {
        raise StaleCursor(
          message="the cursor was made with a different evidence setting",
        )
      }
      if cursor_dataset != dataset {
        raise StaleCursor(
          message="the cursor was made from \{cursor_dataset}, the dataset is \{dataset}",
        )
      }
      if cursor_filter != filter_digest(filter) {
        raise StaleCursor(message="the cursor was made with different filters")
      }
      match @frame.parse_cursor_offset(offset) {
        Some(value) if value >= 0 => value
        _ => raise InvalidCursor(message="bad offset \{offset}")
      }
    }
    _ =>
      raise InvalidCursor(
        message="expected v2:<dataset>:<filter>:compact:<evidence>:<offset>",
      )
  }
}

///|
fn make_compact_cursor(
  dataset : String,
  filter : FindingFilter,
  with_evidence : Bool,
  offset : Int32,
) -> String {
  let evidence = if with_evidence { "1" } else { "0" }
  "v2:\{dataset}:\{filter_digest(filter)}:compact:\{evidence}:\{offset}"
}

///|
/// One compact findings page, bounded by `max_output_bytes` over the exact
/// serialized UTF-8 plus the trailing newline. Evidence is read only for the
/// candidates a page attempt includes.
pub fn DatasetView::findings_compact(
  self : DatasetView,
  filter~ : FindingFilter,
  limit~ : Int32,
  cursor~ : String?,
  max_output_bytes~ : Int32?,
  with_evidence~ : Bool,
  io~ : QueryIo,
) -> Json raise DatasetError {
  if limit <= 0 {
    raise InvalidCursor(message="--limit must be at least 1")
  }
  match max_output_bytes {
    Some(budget) if budget <= 0 =>
      raise BudgetTooSmall(
        message="--max-output-bytes must be positive",
        blocked=None,
      )
    _ => ()
  }
  let dataset = self.dataset_id()
  let offset = match cursor {
    Some(value) => parse_compact_cursor(value, dataset, filter, with_evidence)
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
  let window = if limit > total - start { total - start } else { limit }
  // Only the page window is projected, and each record (with its evidence
  // summary) is built and serialized at most once.
  let items : Array[Json] = []
  let item_bytes : Array[Int32] = []
  let build_item = (i : Int32) => {
    let compact = compact_of(self, selected[start + i])
    let summary = if with_evidence {
      Some(evidence_summary_of(self, compact, io))
    } else {
      None
    }
    let item = compact_json(compact, summary)
    items.push(item)
    item_bytes.push(@utf8.encode(item.stringify()).length())
  }
  let envelope = (n : Int32, candidates : Array[Json]) => {
    let next = start + n
    let page : Map[String, Json] = Map([])
    page["schema"] = Json::string("rille.findings/2")
    page["dataset"] = Json::string(dataset)
    page["total"] = Json::number(total.to_double())
    page["returned"] = Json::number(n.to_double())
    page["offset"] = Json::number(start.to_double())
    page["limit"] = Json::number(n.to_double())
    page["truncated"] = Json::boolean(next < total)
    if next < total {
      page["next_cursor"] = Json::string(
        make_compact_cursor(dataset, filter, with_evidence, next),
      )
    }
    page["candidates"] = Json::array(candidates)
    page["detail"] = Json::string(
      "inspect --id <id> for occurrences and evidence",
    )
    Json::object(page)
  }
  let budget = match max_output_bytes {
    None => {
      for i in 0..<window {
        build_item(i)
      }
      return envelope(window, items)
    }
    Some(budget) => budget
  }
  // Compact JSON: a page of n records is its envelope with an empty
  // `candidates` array, plus every record's bytes, plus n - 1 commas.
  let shell = Array::makei(window + 1, n => serialized_length(envelope(n, [])))
  let mut floor = shell[0]
  for size in shell {
    if size < floor {
      floor = size
    }
  }
  let mut sum = 0
  for i in 0..<window {
    build_item(i)
    sum += item_bytes[i] + (if i > 0 { 1 } else { 0 })
    // When records remain past the window every envelope carries a cursor
    // and grows with `n`, so the first record that does not fit ends the
    // search: it was attempted, not returned. A window that reaches the end
    // has a smaller last envelope (no cursor), so only the smallest one
    // bounds it.
    let bound = if window < total - start { shell[i + 1] } else { floor }
    if bound + sum > budget {
      break
    }
  }
  let mut prefix = 0
  let sizes : Array[Int32] = [shell[0]]
  for i in 0..<items.length() {
    prefix += item_bytes[i] + (if i > 0 { 1 } else { 0 })
    sizes.push(shell[i + 1] + prefix)
  }
  let mut n = items.length()
  while n >= 0 {
    if sizes[n] <= budget {
      if n == 0 && start < total {
        raise BudgetTooSmall(
          message="the next candidate does not fit max_output_bytes=" +
            budget.to_string(),
          blocked=Some(candidate_id(selected[start])),
        )
      }
      let document = envelope(n, items[:n].to_owned())
      // The arithmetic is checked against the exact serialization.
      if serialized_length(document) != sizes[n] {
        raise InvalidJson(message="compact page size arithmetic disagrees")
      }
      return document
    }
    n -= 1
  }
  raise BudgetTooSmall(
    message="no compact findings page fits max_output_bytes=" +
      budget.to_string(),
    blocked=None,
  )
}

///|
/// One group's accumulator.
priv struct Group {
  mut candidates : Int32
  mut occurrences : Int32
  sites : Map[String, Unit]
  evidence : Map[String, Unit]
}

///|
/// Groups by rule: one projection per candidate, one aggregation pass, and no
/// grouping by severity or invented confidence. `limit`, `cursor` and evidence
/// are not accepted here.
pub fn DatasetView::finding_groups(
  self : DatasetView,
  filter~ : FindingFilter,
  max_output_bytes~ : Int32?,
) -> Json raise DatasetError {
  let dataset = self.dataset_id()
  let selected = self.candidates.filter(c => candidate_matches(c, filter))
  selected.sort_by((a, b) => {
    let c = candidate_sort_key(a).compare(candidate_sort_key(b))
    if c != 0 {
      return c
    }
    candidate_id(a).compare(candidate_id(b))
  })
  let groups : Map[String, Group] = Map([])
  let names : Array[String] = []
  for candidate in selected {
    let compact = compact_of(self, candidate)
    let group = match groups.get(compact.rule) {
      Some(existing) => existing
      None => {
        let fresh : Group = {
          candidates: 0,
          occurrences: 0,
          sites: Map([]),
          evidence: Map([]),
        }
        names.push(compact.rule)
        fresh
      }
    }
    for site in json_array_field(candidate, "sites") {
      let text = require_string(site, "site", "candidate \{compact.id} site")
      group.sites[exact_site_key(site, text)] = ()
    }
    for id in compact.evidence_ids {
      group.evidence[id] = ()
    }
    group.candidates = group.candidates + 1
    group.occurrences = group.occurrences + compact.occurrence_count
    groups[compact.rule] = group
  }
  names.sort()
  let items : Array[Json] = []
  for name in names {
    let group = match groups.get(name) {
      Some(value) => value
      None => {
        let empty : Group = {
          candidates: 0,
          occurrences: 0,
          sites: Map([]),
          evidence: Map([]),
        }
        empty
      }
    }
    let m : Map[String, Json] = Map([])
    m["rule"] = Json::string(name)
    m["candidate_count"] = Json::number(group.candidates.to_double())
    m["occurrence_count"] = Json::number(group.occurrences.to_double())
    m["distinct_site_count"] = Json::number(group.sites.length().to_double())
    m["evidence_id_count"] = Json::number(group.evidence.length().to_double())
    items.push(Json::object(m))
  }
  let document : Map[String, Json] = Map([])
  document["schema"] = Json::string("rille.finding-groups/1")
  document["dataset"] = Json::string(dataset)
  document["selected_total"] = Json::number(selected.length().to_double())
  document["groups"] = Json::array(items)
  let result = Json::object(document)
  match max_output_bytes {
    None => result
    Some(budget) =>
      if serialized_length(result) <= budget {
        result
      } else {
        raise BudgetTooSmall(
          message="the grouped response does not fit max_output_bytes=" +
            budget.to_string(),
          blocked=None,
        )
      }
  }
}

///|
/// The UTF-8 byte length of a text: a byte budget is counted in bytes, never
/// in UTF-16 code units or characters.
pub fn utf8_length(text : String) -> Int32 {
  @utf8.encode(text).length()
}

///|
/// The final byte check of an inspect response: the budget covers the exact
/// serialized UTF-8 of the document plus the newline the CLI prints. A
/// successful response never exceeds it; one that cannot fit is an error, never
/// a silently truncated document or an oversized success.
pub fn check_inspect_response_budget(
  document : Json,
  max_output_bytes : Int32?,
  blocked : String?,
) -> Json raise DatasetError {
  match max_output_bytes {
    None => document
    Some(budget) =>
      if serialized_length(document) <= budget {
        document
      } else {
        raise BudgetTooSmall(
          message="the inspect response does not fit max_output_bytes=" +
            budget.to_string(),
          blocked~,
        )
      }
  }
}

///|
/// One inspect result, with the planned artifacts already loaded into `view`.
/// It is deliberately unbudgeted: the caller checks one final response.
fn inspect_loaded(
  view : DatasetView,
  id : String,
  view_name : String,
  max_nodes : Int32,
) -> Json raise DatasetError {
  view.inspect(id~, view=view_name, max_nodes~, max_output_bytes=None)
}

///|
fn excerpt_node_count(result : Json) -> Int32 {
  let mut total = 0
  for excerpt in json_array_field(result, "graphs") {
    total += json_array_field(at(excerpt, "graph"), "nodes").length()
  }
  total
}

///|
/// `inspect` for 1..32 ids. One id keeps the legacy `rille.inspect/1` shape;
/// several share one `rille.inspect-batch/1` envelope in request order. An
/// unknown id fails the whole request. Every planned artifact is read once, and
/// `max_nodes` is the total node budget of the batch.
pub fn DatasetView::inspect_batch(
  self : DatasetView,
  ids~ : Array[String],
  view~ : String,
  max_nodes~ : Int32,
  max_output_bytes~ : Int32?,
  io~ : QueryIo,
) -> Json raise DatasetError {
  if ids.length() == 0 {
    raise InvalidJson(message="give at least one --id")
  }
  if ids.length() > 32 {
    raise InvalidJson(message="at most 32 --id values per request")
  }
  if max_nodes <= 0 {
    raise InvalidJson(message="--max-nodes must be at least 1")
  }
  match max_output_bytes {
    Some(budget) if budget <= 0 =>
      raise BudgetTooSmall(
        message="--max-output-bytes must be positive",
        blocked=None,
      )
    _ => ()
  }
  // Resolve every id to its canonical record before duplicate detection, so two
  // spellings of one candidate can never appear as two results.
  let canonical : Array[String] = []
  for id in ids {
    let candidate = match find_candidate(self.candidates, id) {
      Some(candidate) => candidate
      None => raise NotFound(id~)
    }
    canonical.push(candidate_id(candidate))
  }
  let seen : Map[String, Unit] = Map([])
  for id in canonical {
    if seen.contains(id) {
      raise InvalidJson(message="duplicate --id \{id}")
    }
    seen[id] = ()
  }
  // Plan every id before reading anything: an unknown id fails the request.
  let plans : Array[Array[String]] = []
  for id in canonical {
    plans.push(self.inspect_plan(id~, view~))
  }
  let paths : Array[String] = []
  let planned : Map[String, Unit] = Map([])
  for plan in plans {
    for path in plan {
      if !planned.contains(path) {
        planned[path] = ()
        paths.push(path)
      }
    }
  }
  let evidence : Map[String, String] = Map([])
  let graphs : Map[String, String] = Map([])
  for path in paths {
    let text = io.read(path)
    if path.has_prefix("evidence/") {
      evidence[path] = text
    } else {
      graphs[path] = text
    }
  }
  let loaded = DatasetView::new(
    manifest=self.manifest,
    entries=self.entries,
    candidates=self.candidates,
    diagnostics=self.diagnostics,
    statistics=self.statistics,
    evidence~,
    graphs~,
  )
  if canonical.length() == 1 {
    let id = canonical[0]
    return check_inspect_response_budget(
      inspect_loaded(loaded, id, view, max_nodes),
      max_output_bytes,
      Some(id),
    )
  }
  let results : Array[Json] = []
  let mut remaining = max_nodes
  for id in canonical {
    if view == "graph" && remaining <= 0 {
      raise BudgetTooSmall(
        message="the batch node budget is exhausted before \{id}",
        blocked=Some(id),
      )
    }
    let result = inspect_loaded(loaded, id, view, remaining)
    if view == "graph" {
      remaining -= excerpt_node_count(result)
    }
    let item : Map[String, Json] = Map([])
    item["id"] = Json::string(id)
    item["result"] = result
    results.push(Json::object(item))
  }
  let envelope : Map[String, Json] = Map([])
  envelope["schema"] = Json::string("rille.inspect-batch/1")
  envelope["dataset"] = Json::string(self.dataset_id())
  envelope["view"] = Json::string(view)
  envelope["results"] = Json::array(results)
  envelope["returned"] = Json::number(results.length().to_double())
  check_inspect_response_budget(Json::object(envelope), max_output_bytes, None)
}
