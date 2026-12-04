// Coverage accounting over the stored entry records. The denominator is the
// selection the scan recorded (`analysis_configuration.declarations`), never
// the number of records it produced, and the claim says what the counts can
// support: a complete known scope, a scope whose discovery was incomplete, a
// partial one, or unknown when the records cannot be checked.

///|
/// The statuses an entry record can have, in order.
pub let coverage_entry_statuses : Array[String] = [
  "complete", "partial", "failed", "not_run",
]

///|
let coverage_example_limit : Int32 = 20

///|
fn entry_status_of(entry : Json) -> String {
  json_string_field(entry, "status").unwrap_or("")
}

///|
fn entry_declaration_of(entry : Json) -> @inventory.DeclarationId? {
  match json_field(at(entry, "entry"), "declaration") {
    Some(json) => decode_declaration_id(json)
    None => None
  }
}

///|
fn coverage_entry_id(entry : Json) -> String {
  json_string_field(at(entry, "entry"), "entry_id").unwrap_or("")
}

///|
/// One entry's full trace: its exact declaration and copyable selector, file,
/// start, target, status, reasons and per-stage coverage. Stages an older
/// dataset did not store are reported as `not_available`, never guessed.
fn entry_trace(entry : Json, source_snapshot : String, target : String) -> Json {
  let m : Map[String, Json] = Map([])
  m["entry_id"] = Json::string(coverage_entry_id(entry))
  match entry_declaration_of(entry) {
    Some(declaration) => {
      m["declaration"] = Json::string(declaration.canonical())
      m["selector"] = Json::string(
        declaration.selector(source_snapshot~, target~),
      )
      m["package"] = Json::string(declaration.package_path())
      m["start"] = Json::array([
        Json::number(declaration.start_line().to_double()),
        Json::number(declaration.start_col().to_double()),
      ])
    }
    None => m["declaration"] = Json::null()
  }
  m["file"] = Json::string(json_string_field(entry, "file").unwrap_or(""))
  m["target"] = Json::string(target)
  m["status"] = Json::string(entry_status_of(entry))
  m["reasons"] = match json_field(entry, "reasons") {
    Some(Json::Array(_) as reasons) => reasons
    _ => Json::array([])
  }
  m["stages"] = match json_field(entry, "stages") {
    Some(Json::Object(_) as stages) => stages
    _ => Json::string("not_available")
  }
  Json::object(m)
}

///|
fn count_object(counts : Map[String, Int32]) -> Json {
  let names : Array[String] = counts.keys().collect()
  names.sort()
  let m : Map[String, Json] = Map([])
  for name in names {
    m[name] = Json::number(counts.get(name).unwrap_or(0).to_double())
  }
  Json::object(m)
}

///|
fn bump(
  map : Map[String, Map[String, Int32]],
  key : String,
  status : String,
) -> Unit {
  let inner = match map.get(key) {
    Some(value) => value
    None => {
      let fresh : Map[String, Int32] = Map([])
      map[key] = fresh
      fresh
    }
  }
  inner[status] = inner.get(status).unwrap_or(0) + 1
}

///|
fn nested_counts(map : Map[String, Map[String, Int32]]) -> Json {
  let names : Array[String] = map.keys().collect()
  names.sort()
  let m : Map[String, Json] = Map([])
  for name in names {
    m[name] = count_object(map.get(name).unwrap_or(Map([])))
  }
  Json::object(m)
}

///|
/// The accounting of a dataset's entry records against its recorded
/// selection and discovery. `selected` is `None` for a dataset that did not
/// record its selection; `discovery_complete` is `None` when the dataset did
/// not record discovery. Neither is ever guessed complete.
fn coverage_accounting(
  entries : Array[Json],
  selected~ : Array[@inventory.DeclarationId]?,
  discovery_complete~ : Bool?,
  discovery_failures~ : Array[Json],
  declaration_gaps~ : Array[Json],
  source_snapshot~ : String,
  target~ : String,
  examples~ : Bool,
) -> Json {
  let statuses : Map[String, Int32] = Map([])
  let reasons : Map[String, Int32] = Map([])
  let by_kind : Map[String, Map[String, Int32]] = Map([])
  let by_package : Map[String, Map[String, Int32]] = Map([])
  let incomplete_files : Map[String, Map[String, Int32]] = Map([])
  let failures : Array[Json] = []
  let mut failures_omitted = 0
  let record_counts : Map[@inventory.DeclarationId, Int32] = Map([])
  let mut undecodable = 0
  for entry in entries {
    let status = entry_status_of(entry)
    statuses[status] = statuses.get(status).unwrap_or(0) + 1
    match entry_declaration_of(entry) {
      Some(declaration) => {
        record_counts[declaration] = record_counts.get(declaration).unwrap_or(0) +
          1
        bump(by_kind, declaration.kind().name(), status)
        let package_name = if declaration.package_path() == "" {
          "<root>"
        } else {
          declaration.package_path()
        }
        bump(by_package, package_name, status)
      }
      None => undecodable += 1
    }
    match json_field(entry, "reasons") {
      Some(Json::Array(values)) =>
        for value in values {
          match value {
            Json::String(reason) =>
              reasons[reason] = reasons.get(reason).unwrap_or(0) + 1
            _ => ()
          }
        }
      _ => ()
    }
    if status != "complete" {
      bump(
        incomplete_files,
        json_string_field(entry, "file").unwrap_or(""),
        status,
      )
      if !examples || failures.length() >= coverage_example_limit {
        failures_omitted += 1
      } else {
        failures.push(entry_trace(entry, source_snapshot, target))
      }
    }
  }
  let count = (name : String) => statuses.get(name).unwrap_or(0)
  let buckets = count("complete") +
    count("partial") +
    count("failed") +
    count("not_run")
  // Match the records against the recorded selection.
  let mut duplicate_records = 0
  let mut missing_records = 0
  let mut unselected_records = 0
  match selected {
    Some(list) => {
      let selected_set : Map[@inventory.DeclarationId, Unit] = Map([])
      for declaration in list {
        selected_set[declaration] = ()
        match record_counts.get(declaration) {
          Some(n) if n > 1 => duplicate_records += n - 1
          Some(_) => ()
          None => missing_records += 1
        }
      }
      for declaration, _ in record_counts {
        if !selected_set.contains(declaration) {
          unselected_records += 1
        }
      }
    }
    None => ()
  }
  let consistent = selected is Some(_) &&
    undecodable == 0 &&
    duplicate_records == 0 &&
    missing_records == 0 &&
    unselected_records == 0 &&
    buckets == entries.length()
  let (claim, claim_reason) = if selected is None {
    ("unknown", "the dataset did not record its selection")
  } else if !consistent {
    (
      "unknown", "the entry records do not match the recorded selection one to one",
    )
  } else if discovery_complete is None {
    ("unknown", "the dataset did not record whether discovery was complete")
  } else if discovery_complete is Some(false) {
    (
      "discovery_incomplete", "some directories could not be listed or classified; declarations below them are unknown",
    )
  } else if declaration_gaps.length() > 0 {
    (
      "discovery_incomplete", "some files or package configs could not be read, parsed or targeted; their declarations may be missing from the selection",
    )
  } else if count("complete") != entries.length() {
    (
      "partial", "every selected declaration has a record, but not every record is complete",
    )
  } else {
    (
      "complete_known_scope", "every selected declaration of the discovered module completed; this says nothing about code outside the selection",
    )
  }
  let m : Map[String, Json] = Map([])
  m["selected"] = match selected {
    Some(list) => Json::number(list.length().to_double())
    None => Json::string("not_available")
  }
  m["records"] = Json::number(entries.length().to_double())
  m["complete"] = Json::number(count("complete").to_double())
  m["partial"] = Json::number(count("partial").to_double())
  m["failed"] = Json::number(count("failed").to_double())
  m["not_run"] = Json::number(count("not_run").to_double())
  m["bucket_sum"] = Json::number(buckets.to_double())
  // Arithmetic only: the buckets sum to the records. It is not a coverage
  // claim; `complete_claim` is.
  m["invariant_ok"] = Json::boolean(buckets == entries.length())
  m["records_match_selection"] = Json::boolean(consistent)
  m["duplicate_records"] = Json::number(duplicate_records.to_double())
  m["missing_records"] = Json::number(missing_records.to_double())
  m["unselected_records"] = Json::number(unselected_records.to_double())
  m["discovery_complete"] = match discovery_complete {
    Some(value) => Json::boolean(value)
    None => Json::string("not_available")
  }
  m["discovery_failures"] = bounded_list(discovery_failures)
  m["declaration_gaps"] = bounded_list(declaration_gaps)
  m["complete_claim"] = Json::string(claim)
  m["claim_reason"] = Json::string(claim_reason)
  m["target"] = Json::string(target)
  m["by_status"] = count_object(statuses)
  m["by_reason"] = count_object(reasons)
  m["by_declaration_kind"] = nested_counts(by_kind)
  m["by_package"] = nested_counts(by_package)
  m["incomplete_files"] = Json::number(incomplete_files.length().to_double())
  if examples {
    m["failures"] = Json::array(failures)
    m["failures_omitted"] = Json::number(failures_omitted.to_double())
  }
  Json::object(m)
}

///|
fn bounded_list(items : Array[Json]) -> Json {
  let shown : Array[Json] = []
  for item in items {
    if shown.length() >= coverage_example_limit {
      break
    }
    shown.push(item)
  }
  Json::object(
    Map([
      ("count", Json::number(items.length().to_double())),
      ("items", Json::array(shown)),
      ("omitted", Json::number((items.length() - shown.length()).to_double())),
    ]),
  )
}

///|
/// The diagnostic kinds that leave a file's declarations unknown. A missing
/// `moon.pkg` is not one: such a directory is not a package, and its files
/// are recorded as excluded.
let gap_diagnostic_kinds : Array[String] = [
  "parser", "unreadable", "unknown_target",
]

///|
/// The places whose declarations discovery could not establish: one item per
/// kind and file (or config path), in first-seen order.
fn declaration_gaps_of(
  diagnostics : Array[(String, String, String)],
  config_states : Array[(String, String)],
) -> Array[Json] {
  let seen : Map[String, Unit] = Map([])
  let out : Array[Json] = []
  for diagnostic in diagnostics {
    let (kind, path, message) = diagnostic
    if !gap_diagnostic_kinds.contains(kind) {
      continue
    }
    let key = kind + "\u{0}" + path
    if seen.contains(key) {
      continue
    }
    seen[key] = ()
    out.push(
      Json::object(
        Map([
          ("kind", Json::string(kind)),
          ("path", Json::string(path)),
          ("message", Json::string(message)),
        ]),
      ),
    )
  }
  for config in config_states {
    let (path, state) = config
    if state == "invalid" || state == "unreadable" {
      out.push(
        Json::object(
          Map([
            ("kind", Json::string("package_config_" + state)),
            ("path", Json::string(path)),
            ("message", Json::string("the package config is " + state)),
          ]),
        ),
      )
    }
  }
  out
}

///|
/// Coverage accounting for every selected entry of a freshly built dataset:
/// counts from the records, the selection recorded independently of them, the
/// discovery state of the snapshot, and the first 20 non-complete entries
/// with their full trace. The rest are paged with `rille coverage`.
pub fn Dataset::coverage_summary(self : Dataset) -> Json {
  let failures = self.snapshot_inputs
    .discovery_failures()
    .map(failure => {
      Json::object(
        Map([
          ("path", Json::string(failure.path())),
          ("code", Json::string(failure.code())),
          ("message", Json::string(failure.message())),
        ]),
      )
    })
  let gaps = declaration_gaps_of(
    self.diagnostics.map(d => {
      (d.kind, d.file.unwrap_or(d.package_path), d.message)
    }),
    self.snapshot_inputs
    .inputs()
    .filter(input => input.kind() != @inventory.InputKind::Source)
    .map(input => (input.relative_path(), input.state().text())),
  )
  coverage_accounting(
    self.entries.map(entry => entry.to_json()),
    selected=Some(self.configuration.scope_declarations),
    discovery_complete=Some(self.snapshot_inputs.discovery_complete()),
    discovery_failures=failures,
    declaration_gaps=gaps,
    source_snapshot=self.snapshot.id(),
    target=self.snapshot.target,
    examples=true,
  )
}

///|
/// The recorded selection of a stored dataset, or `None` when it has none.
fn view_selection(view : DatasetView) -> Array[@inventory.DeclarationId]? {
  match
    json_field(at(view.manifest, "analysis_configuration"), "declarations") {
    Some(Json::Array(values)) => {
      let out : Array[@inventory.DeclarationId] = []
      for value in values {
        match decode_declaration_id(value) {
          Some(declaration) => out.push(declaration)
          None => return None
        }
      }
      Some(out)
    }
    _ => None
  }
}

///|
fn view_discovery(view : DatasetView) -> (Bool?, Array[Json]) {
  let inputs = at(view.manifest, "source_inputs")
  let complete = match json_field(inputs, "discovery_complete") {
    Some(Json::True) => Some(true)
    Some(Json::False) => Some(false)
    _ => None
  }
  let failures = match json_field(inputs, "discovery_failures") {
    Some(Json::Array(values)) => values.copy()
    _ => []
  }
  (complete, failures)
}

///|
/// The coverage accounting of a stored dataset, without examples.
pub fn DatasetView::coverage_summary(
  self : DatasetView,
) -> Json raise DatasetError {
  let (complete, failures) = view_discovery(self)
  let configs : Array[(String, String)] = []
  match json_field(at(self.manifest, "source_inputs"), "inputs") {
    Some(Json::Array(inputs)) =>
      for input in inputs {
        match json_string_field(input, "kind") {
          Some("source") | None => ()
          Some(_) =>
            configs.push(
              (
                json_string_field(input, "path").unwrap_or(""),
                json_string_field(at(input, "read"), "state").unwrap_or(""),
              ),
            )
        }
      }
    _ => ()
  }
  let gaps = declaration_gaps_of(
    self.diagnostics.map(d => {
      (
        json_string_field(d, "kind").unwrap_or(""),
        json_string_field(d, "file").unwrap_or(
          json_string_field(d, "package").unwrap_or(""),
        ),
        json_string_field(d, "message").unwrap_or(""),
      )
    }),
    configs,
  )
  coverage_accounting(
    self.entries,
    selected=view_selection(self),
    discovery_complete=complete,
    discovery_failures=failures,
    declaration_gaps=gaps,
    source_snapshot=self.snapshot_id(),
    target=manifest_target(self.manifest),
    examples=false,
  )
}

///|
fn parse_coverage_cursor(
  cursor : String,
  dataset : String,
  status : String?,
) -> Int32 raise DatasetError {
  let parts = cursor.split(":").collect()
  match parts {
    [version, cursor_dataset, cursor_status, offset] => {
      if version != "cov1" {
        raise InvalidCursor(message="not a coverage cursor")
      }
      if cursor_dataset != dataset {
        raise StaleCursor(
          message="the cursor was made from \{cursor_dataset}, the dataset is \{dataset}",
        )
      }
      if cursor_status != status.unwrap_or("*") {
        raise StaleCursor(message="the cursor was made with another --status")
      }
      match @frame.parse_cursor_offset(offset) {
        Some(value) => value
        None => raise InvalidCursor(message="bad offset \{offset}")
      }
    }
    _ =>
      raise InvalidCursor(message="expected cov1:<dataset>:<status>:<offset>")
  }
}

///|
/// The coverage dimensions `coverage --group-by` pages.
pub let coverage_group_dimensions : Array[String] = [
  "package", "reason", "declaration-kind", "status",
]

///|
/// The summary every coverage page carries: the counts, the accounting checks
/// and the claim, and only counts of discovery failures and declaration gaps.
/// Nothing in it grows with the number of packages, reasons or kinds; those
/// breakdowns are paged by `coverage_groups`.
fn bounded_coverage_summary(summary : Json) -> Json {
  let m : Map[String, Json] = Map([])
  for
    key in [
      "selected", "records", "complete", "partial", "failed", "not_run", "bucket_sum",
      "invariant_ok", "records_match_selection", "duplicate_records", "missing_records",
      "unselected_records", "discovery_complete", "complete_claim", "claim_reason",
      "target", "incomplete_files",
    ] {
    match json_field(summary, key) {
      Some(value) => m[key] = value
      None => ()
    }
  }
  for key in ["discovery_failures", "declaration_gaps"] {
    match json_field(summary, key) {
      Some(list) =>
        m[key + "_count"] = json_field(list, "count").unwrap_or(
          Json::number(0.0),
        )
      None => ()
    }
  }
  Json::object(m)
}

///|
/// The largest window of at most `limit` of the `available` items whose page
/// fits `budget`, built from the window only. Each item is built and
/// serialized once; the page size of `n` items is the envelope's size with no
/// items, plus the items' bytes, plus `n - 1` commas, and the page returned is
/// measured once more as a whole. At most one item past the page is built. An
/// item that alone does not fit is refused, never skipped, so a cursor always
/// progresses.
fn fit_window(
  available : Int32,
  limit : Int32,
  budget : Int32?,
  item : (Int32) -> Json,
  envelope : (Int32, Array[Json]) -> Json,
  blocked : (Int32) -> String,
  what : String,
) -> Json raise DatasetError {
  let most = if limit < available { limit } else { available }
  let budget = match budget {
    None => return envelope(most, Array::makei(most, item))
    Some(budget) => budget
  }
  let items : Array[Json] = []
  let mut bytes = 0
  while items.length() < most {
    let next = item(items.length())
    let size = @utf8.encode(next.stringify()).length()
    let n = items.length() + 1
    let total = serialized_length(envelope(n, [])) + bytes + size + (n - 1)
    if total > budget {
      break
    }
    items.push(next)
    bytes += size
  }
  if items.length() == 0 && available > 0 {
    raise BudgetTooSmall(
      message="the next \{what} does not fit max_output_bytes=" +
        budget.to_string(),
      blocked=Some(blocked(0)),
    )
  }
  let document = envelope(items.length(), items)
  if serialized_length(document) > budget {
    raise BudgetTooSmall(
      message="no coverage page fits max_output_bytes=" + budget.to_string(),
      blocked=None,
    )
  }
  document
}

///|
/// One page of entry traces, filtered by status (all when `None`), in stored
/// order, with the bounded summary. The cursor is bound to the dataset and the
/// filter; the page is the longest prefix that fits `max_output_bytes` (exact
/// UTF-8 plus LF), and an entry that alone does not fit is refused rather than
/// skipped, so a cursor always progresses. Only the stored entry records are
/// read, never graphs or evidence.
pub fn DatasetView::coverage_page(
  self : DatasetView,
  status~ : String?,
  limit~ : Int32,
  cursor~ : String?,
  max_output_bytes~ : Int32?,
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
  let snapshot = self.snapshot_id()
  let target = manifest_target(self.manifest)
  let offset = match cursor {
    Some(value) => parse_coverage_cursor(value, dataset, status)
    None => 0
  }
  let selected = match status {
    Some(wanted) => self.entries.filter(e => entry_status_of(e) == wanted)
    None => self.entries.copy()
  }
  let total = selected.length()
  let start = if offset > total { total } else { offset }
  let summary = bounded_coverage_summary(self.coverage_summary())
  let status_text = match status {
    Some(value) => value
    None => "all"
  }
  fit_window(
    total - start,
    limit,
    max_output_bytes,
    i => entry_trace(selected[start + i], snapshot, target),
    (n, items) => {
      let next = start + n
      let page : Map[String, Json] = Map([])
      page["schema"] = Json::string("rille.coverage/1")
      page["dataset"] = Json::string(dataset)
      page["source_snapshot"] = Json::string(snapshot)
      page["target"] = Json::string(target)
      page["status"] = Json::string(status_text)
      page["summary"] = summary
      page["total"] = Json::number(total.to_double())
      page["returned"] = Json::number(n.to_double())
      page["offset"] = Json::number(start.to_double())
      page["truncated"] = Json::boolean(next < total)
      if next < total {
        page["next_cursor"] = Json::string(
          "cov1:\{dataset}:\{status.unwrap_or("*")}:\{next}",
        )
      }
      page["entries"] = Json::array(items)
      Json::object(page)
    },
    i => coverage_entry_id(selected[start + i]),
    "entry",
  )
}

///|
fn parse_coverage_group_cursor(
  cursor : String,
  dataset : String,
  dimension : String,
  status : String?,
) -> Int32 raise DatasetError {
  let parts = cursor.split(":").collect()
  match parts {
    [version, cursor_dataset, cursor_dimension, cursor_status, offset] => {
      if version != "covg1" {
        raise InvalidCursor(message="not a coverage aggregate cursor")
      }
      if cursor_dataset != dataset {
        raise StaleCursor(
          message="the cursor was made from \{cursor_dataset}, the dataset is \{dataset}",
        )
      }
      if cursor_dimension != dimension {
        raise StaleCursor(message="the cursor was made with another --group-by")
      }
      if cursor_status != status.unwrap_or("*") {
        raise StaleCursor(message="the cursor was made with another --status")
      }
      match @frame.parse_cursor_offset(offset) {
        Some(value) => value
        None => raise InvalidCursor(message="bad offset \{offset}")
      }
    }
    _ =>
      raise InvalidCursor(
        message="expected covg1:<dataset>:<group-by>:<status>:<offset>",
      )
  }
}

///|
/// The groups of one dimension, in ascending key order, from the same
/// accounting as the summary: `count` per group, and for packages and
/// declaration kinds the per-status counts too.
fn coverage_group_rows(accounting : Json, dimension : String) -> Array[Json] {
  let field = match dimension {
    "package" => "by_package"
    "reason" => "by_reason"
    "declaration-kind" => "by_declaration_kind"
    _ => "by_status"
  }
  let map = match json_field(accounting, field) {
    Some(Json::Object(map)) => map
    _ => Map([])
  }
  let keys = map.keys().collect()
  keys.sort()
  keys.map(key => {
    let row : Map[String, Json] = Map([])
    row["key"] = Json::string(key)
    match map.get(key) {
      Some(Json::Number(_) as count) => row["count"] = count
      Some(Json::Object(by_status) as nested) => {
        let mut total = 0.0
        for _, value in by_status {
          match value {
            Json::Number(n, ..) => total += n
            _ => ()
          }
        }
        row["count"] = Json::number(total)
        row["by_status"] = nested
      }
      _ => row["count"] = Json::number(0.0)
    }
    Json::object(row)
  })
}

///|
/// One page of the coverage breakdown along `dimension` (`package`, `reason`,
/// `declaration-kind` or `status`), over the entries with `status` (all when
/// `None`). Groups come in ascending key order; the cursor is bound to the
/// dataset, the dimension and the filter, and never accepted as an entry
/// cursor. The budget rule is the entry page's.
pub fn DatasetView::coverage_groups(
  self : DatasetView,
  group_by~ : String,
  status~ : String?,
  limit~ : Int32,
  cursor~ : String?,
  max_output_bytes~ : Int32?,
) -> Json raise DatasetError {
  if !coverage_group_dimensions.contains(group_by) {
    raise InvalidCursor(
      message="unknown --group-by \{group_by}; expected " +
        coverage_group_dimensions.join(", "),
    )
  }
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
  let snapshot = self.snapshot_id()
  let target = manifest_target(self.manifest)
  let offset = match cursor {
    Some(value) => parse_coverage_group_cursor(value, dataset, group_by, status)
    None => 0
  }
  let full = self.coverage_summary()
  let accounting = match status {
    None => full
    Some(wanted) =>
      coverage_accounting(
        self.entries.filter(e => entry_status_of(e) == wanted),
        selected=None,
        discovery_complete=None,
        discovery_failures=[],
        declaration_gaps=[],
        source_snapshot=snapshot,
        target~,
        examples=false,
      )
  }
  let rows = coverage_group_rows(accounting, group_by)
  let summary = bounded_coverage_summary(full)
  let total = rows.length()
  let start = if offset > total { total } else { offset }
  fit_window(
    total - start,
    limit,
    max_output_bytes,
    i => rows[start + i],
    (n, items) => {
      let next = start + n
      let page : Map[String, Json] = Map([])
      page["schema"] = Json::string("rille.coverage-groups/1")
      page["dataset"] = Json::string(dataset)
      page["source_snapshot"] = Json::string(snapshot)
      page["target"] = Json::string(target)
      page["group_by"] = Json::string(group_by)
      page["status"] = Json::string(status.unwrap_or("all"))
      page["summary"] = summary
      page["total"] = Json::number(total.to_double())
      page["returned"] = Json::number(n.to_double())
      page["offset"] = Json::number(start.to_double())
      page["truncated"] = Json::boolean(next < total)
      if next < total {
        page["next_cursor"] = Json::string(
          "covg1:\{dataset}:\{group_by}:\{status.unwrap_or("*")}:\{next}",
        )
      }
      page["groups"] = Json::array(items)
      Json::object(page)
    },
    i => json_string_field(rows[start + i], "key").unwrap_or(""),
    "group",
  )
}
