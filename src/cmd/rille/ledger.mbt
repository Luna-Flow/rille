// The ledger commands: the only place that touches a ledger directory. The
// dataset stays read-only; every write goes to the ledger.

///|
fn json_field(json : Json, key : String) -> Json? {
  match json {
    Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn json_array_field(json : Json, key : String) -> Array[Json] {
  match json_field(json, key) {
    Some(Json::Array(items)) => items
    _ => []
  }
}

///|
fn json_string_field(json : Json, key : String) -> String? {
  match json_field(json, key) {
    Some(Json::String(text)) => Some(text)
    _ => None
  }
}

///|
/// The ledger directory and the dataset it belongs to, both normalized and
/// proved distinct: one directory may never contain the other.
fn ledger_paths(
  db : String,
  ledger : String,
) -> (String, String) raise CliError {
  let db_path = trim_trailing_slash(db)
  let ledger_path = trim_trailing_slash(ledger)
  if db_path == "" || ledger_path == "" {
    raise Usage("ledger: --db and --ledger both need a path")
  }
  if db_path == ledger_path {
    raise Usage("ledger: --db and --ledger must be different directories")
  }
  if ledger_path.has_prefix(db_path + "/") {
    raise Usage("ledger: the ledger may not live inside the dataset")
  }
  if db_path.has_prefix(ledger_path + "/") {
    raise Usage("ledger: the dataset may not live inside the ledger")
  }
  (db_path, ledger_path)
}

///|
fn trim_trailing_slash(path : String) -> String {
  let mut out = path
  while out.length() > 1 && out.has_suffix("/") {
    out = out.clamped_view(end=out.length() - 1).to_owned()
  }
  out
}

///|
fn ledger_mkdir_p(path : String) -> Unit raise CliError {
  if path == "" || @fs.path_exists(path) {
    return
  }
  match path.rev_find("/") {
    Some(i) if i > 0 => ledger_mkdir_p(path.clamped_view(end=i).to_owned())
    _ => ()
  }
  @fs.create_dir(path) catch {
    _ => raise Unreadable("cannot create the directory \{path}")
  }
}

///|
/// Writes one new file and refuses to replace an existing one. The platform
/// offers no atomic rename here, so creation is a single-writer check followed
/// by a write, and a partial write is detected when the ledger is replayed.
fn write_exclusive(path : String, text : String) -> Unit raise CliError {
  if @fs.path_exists(path) {
    raise Usage("the file already exists: " + path)
  }
  @fs.write_string_to_file(path, text) catch {
    _ => raise Unreadable("cannot write " + path)
  }
}

///|
fn read_json_file(path : String) -> Json raise CliError {
  let text = @fs.read_file_to_string(path) catch {
    _ => raise Unreadable("cannot read " + path)
  }
  @dataset.parse_json(text) catch {
    e => raise Invalid("\{path}: \{e}")
  }
}

///|
fn ledger_meta_of_db(
  db : String,
  view : @dataset.DatasetView,
) -> @ledger.LedgerMeta raise CliError {
  let dataset_id = view.dataset_id() catch { e => raise Invalid("\{db}: \{e}") }
  let snapshot = view.snapshot_id() catch { e => raise Invalid("\{db}: \{e}") }
  let analysis_key = match json_string_field(view.manifest(), "analysis_key") {
    Some(text) => text
    _ => raise Invalid("the dataset \{db} has no analysis key")
  }
  @ledger.LedgerMeta::new(
    schema=@ledger.ledger_schema,
    dataset_id~,
    source_snapshot_id=snapshot,
    analysis_key~,
  )
}

///|
/// The events stored in a ledger, in sequence. A missing, duplicated or
/// unreadable event file is an error: a partial ledger is never repaired.
fn read_events(ledger : String) -> Array[Json] raise CliError {
  let dir = ledger + "/events"
  if !@fs.path_exists(dir) {
    raise Invalid("the ledger has no events directory: " + dir)
  }
  let names = @fs.read_dir(dir) catch {
    _ => raise Unreadable("cannot read " + dir)
  }
  let sorted : Array[String] = names.map(name => name)
  sorted.sort()
  let events : Array[Json] = []
  for name in sorted {
    if !name.has_suffix(".json") {
      raise Invalid("unexpected file in the ledger events directory: " + name)
    }
    let path = dir + "/" + name
    let text = @fs.read_file_to_string(path) catch {
      _ => raise Invalid("cannot read the event file " + path)
    }
    let json = @dataset.parse_json(text) catch {
      _ => raise Invalid("the event file " + path + " is incomplete")
    }
    events.push(json)
  }
  events
}

///|
/// The ledger must name exactly the dataset it is opened against: the dataset
/// id, the source snapshot and the analysis key. Every entry point checks this
/// before it reads an event payload or writes anything.
fn require_ledger_identity(
  meta : @ledger.LedgerMeta,
  view : @dataset.DatasetView,
) -> Unit raise CliError {
  let dataset_id = view.dataset_id() catch { e => raise Invalid("\{e}") }
  let snapshot = view.snapshot_id() catch { e => raise Invalid("\{e}") }
  let analysis_key = match json_string_field(view.manifest(), "analysis_key") {
    Some(text) => text
    _ => raise Invalid("the dataset has no analysis key")
  }
  if meta.dataset_id != dataset_id {
    raise Invalid(
      "the ledger names dataset \{meta.dataset_id}, the input dataset is \{dataset_id}",
    )
  }
  if meta.source_snapshot_id != snapshot {
    raise Invalid(
      "the ledger names source snapshot \{meta.source_snapshot_id}, the input snapshot is \{snapshot}",
    )
  }
  if meta.analysis_key != analysis_key {
    raise Invalid(
      "the ledger names analysis key \{meta.analysis_key}, the input analysis key is \{analysis_key}",
    )
  }
}

///|
/// The ledger files, decoded: meta, raw events, replayed state and the dataset
/// view they were checked against.
fn load_ledger(
  db : String,
  ledger : String,
) -> (
  @ledger.LedgerMeta,
  Array[Json],
  @ledger.LedgerState,
  @dataset.DatasetView,
) raise CliError {
  let view = read_metadata(db)
  let ledger_json = read_json_file(ledger + "/ledger.json")
  let meta = @ledger.ledger_meta_of_json(ledger_json) catch {
    e => raise Invalid("\{e}")
  }
  require_ledger_identity(meta, view)
  let events = read_events(ledger)
  let state = @ledger.replay(meta, events) catch { e => raise Invalid("\{e}") }
  (meta, events, state, view)
}

///|
fn read_ledger(
  db : String,
  ledger : String,
) -> (@ledger.LedgerState, @dataset.DatasetView) raise CliError {
  let (_, _, state, view) = load_ledger(db, ledger)
  (state, view)
}

///|
fn write_event(
  ledger : String,
  event : @ledger.LedgerEvent,
) -> Unit raise CliError {
  let path = ledger + "/" + @ledger.event_path(event.seq)
  match path.rev_find("/") {
    Some(i) => ledger_mkdir_p(path.clamped_view(end=i).to_owned())
    None => ()
  }
  write_exclusive(path, @ledger.event_json(event).stringify(indent=2) + "\n")
}

///|
/// Appends one event: replay, check the ledger against the dataset, build the
/// event in memory, replay again with the proposed event, check again, and only
/// then write. A rejected event leaves every byte untouched.
fn append_ledger(
  db : String,
  ledger : String,
  build : (@ledger.LedgerState) -> @ledger.LedgerEvent raise CliError,
) -> String raise CliError {
  let (db_path, ledger_path) = ledger_paths(db, ledger)
  let (meta, events, state, view) = load_ledger(db_path, ledger_path)
  validate_external(state, view, db_path, ledger_path)
  let event = build(state)
  let proposed_events = events.copy()
  proposed_events.push(@ledger.event_json(event))
  let proposed = @ledger.replay(meta, proposed_events) catch {
    e => raise Invalid("\{e}")
  }
  validate_external(proposed, view, db_path, ledger_path)
  write_event(ledger_path, event)
  let report : Map[String, Json] = Map([])
  report["schema"] = Json::string("rille.ledger-event/1")
  report["ledger"] = Json::string(ledger_path)
  report["seq"] = Json::number(event.seq.to_double())
  report["event_id"] = Json::string(event.event_id)
  report["type"] = Json::string(event.kind)
  Json::object(report).stringify() + "\n"
}

///|
/// Refuses a ledger whose references do not hold against this dataset. The
/// validator is the same one `ledger validate` runs, so a query or an append is
/// never accepted on unchecked references.
fn validate_external(
  state : @ledger.LedgerState,
  view : @dataset.DatasetView,
  db : String,
  ledger : String,
) -> Unit raise CliError {
  let inputs = validator_inputs(state, view, db, ledger)
  let problems = @ledger.validate_ledger(state, inputs)
  if problems.length() > 0 {
    raise Invalid("the ledger does not validate: " + problems.join("; "))
  }
}

///|
/// The source paths the dataset names, from its stored source inputs.
fn source_paths_of(view : @dataset.DatasetView) -> Map[String, Unit] {
  let out : Map[String, Unit] = Map([])
  let source_inputs = json_field(view.manifest(), "source_inputs").unwrap_or(
    Json::null(),
  )
  for input in json_array_field(source_inputs, "inputs") {
    match json_string_field(input, "path") {
      Some(path) =>
        match json_string_field(input, "kind") {
          Some(kind) => if kind == "source" { out[path] = () }
          None => ()
        }
      None => ()
    }
  }
  out
}

///|
/// analyzer evidence id -> its candidate, from the candidates' declared ids.
fn analyzer_evidence_map(view : @dataset.DatasetView) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for candidate in view.candidates() {
    let id = match json_string_field(candidate, "id") {
      Some(text) => text
      _ => continue
    }
    for value in json_array_field(candidate, "evidence_ids") {
      match value {
        Json::String(text) => out[text] = id
        _ => ()
      }
    }
  }
  out
}

///|
/// The analyzer records this ledger actually cites, read from the dataset's own
/// evidence artifacts and verified before they are trusted.
fn cited_analyzer_records(
  state : @ledger.LedgerState,
  view : @dataset.DatasetView,
  db : String,
) -> Map[String, String] raise CliError {
  let declared = analyzer_evidence_map(view)
  let wanted : Map[String, Array[String]] = Map([])
  for evidence_id in state.evidence_order {
    match state.evidence.get(evidence_id) {
      Some(evidence) =>
        for analyzer_id in evidence.analyzer_evidence_ids {
          match declared.get(analyzer_id) {
            Some(candidate) =>
              match wanted.get(candidate) {
                Some(list) =>
                  if !list.contains(analyzer_id) {
                    list.push(analyzer_id)
                  }
                None => wanted[candidate] = [analyzer_id]
              }
            None => ()
          }
        }
      None => ()
    }
  }
  let found : Map[String, String] = Map([])
  if wanted.length() == 0 {
    return found
  }
  // A stored analyzer record names the analysis key of its dataset; fall back
  // to the dataset id only for a dataset without one.
  let expected_dataset = match
    json_string_field(view.manifest(), "analysis_key") {
    Some(text) =>
      if text != "" {
        text
      } else {
        view.dataset_id() catch {
          e => raise Invalid("\{e}")
        }
      }
    None => view.dataset_id() catch { e => raise Invalid("\{e}") }
  }
  let io = @dataset.QueryIo::new(loader=payload_loader(db, view.manifest()))
  for candidate, ids in wanted {
    let plan = view.inspect_plan(id=candidate, view="evidence") catch {
      e => raise Invalid("\{e}")
    }
    for path in plan {
      let text = io.read(path) catch {
        e =>
          raise Invalid(
            "cannot read the analyzer evidence of \{candidate}: \{e}",
          )
      }
      let records = @dataset.parse_jsonl(text) catch {
        e => raise Invalid("\{path}: \{e}")
      }
      for record in records {
        let id = match json_string_field(record, "id") {
          Some(text) => text
          _ => continue
        }
        if !ids.contains(id) {
          continue
        }
        let owner = match json_string_field(record, "candidate") {
          Some(text) => text
          _ => ""
        }
        if owner != candidate {
          raise Invalid(
            "the analyzer record \{id} belongs to \{owner}, not to \{candidate}",
          )
        }
        let dataset = match json_string_field(record, "dataset") {
          Some(text) => text
          _ => ""
        }
        if dataset != expected_dataset {
          raise Invalid(
            "the analyzer record \{id} belongs to dataset \{dataset}, the dataset is \{expected_dataset}",
          )
        }
        found[id] = candidate
      }
    }
    for id in ids {
      if !found.contains(id) {
        raise Invalid(
          "the ledger cites analyzer evidence \{id}, which the dataset does not store for \{candidate}",
        )
      }
    }
  }
  found
}

///|
/// The exact contents of the artifacts this ledger cites. Only the referenced
/// paths are read; a missing or unreadable file is an error, never empty text.
fn cited_artifacts(
  state : @ledger.LedgerState,
  ledger : String,
) -> Map[String, String] raise CliError {
  let contents : Map[String, String] = Map([])
  for evidence_id in state.evidence_order {
    match state.evidence.get(evidence_id) {
      Some(evidence) =>
        for artifact in evidence.artifacts {
          if contents.contains(artifact.path) {
            continue
          }
          let text = @fs.read_file_to_string(ledger + "/" + artifact.path) catch {
            _ =>
              raise Unreadable(
                "the evidence \{evidence_id} names the unreadable artifact \{artifact.path}",
              )
          }
          contents[artifact.path] = text
        }
      None => ()
    }
  }
  contents
}

///|
/// The dataset facts a ledger is checked against.
fn validator_inputs(
  state : @ledger.LedgerState,
  view : @dataset.DatasetView,
  db : String,
  ledger : String,
) -> @ledger.ValidatorInputs raise CliError {
  let candidate_evidence : Map[String, Array[String]] = Map([])
  for candidate in view.candidates() {
    let id = match json_string_field(candidate, "id") {
      Some(text) => text
      _ => raise Invalid("a candidate record has no id")
    }
    let ids : Array[String] = []
    for value in json_array_field(candidate, "evidence_ids") {
      match value {
        Json::String(text) => ids.push(text)
        _ => ()
      }
    }
    candidate_evidence[id] = ids
  }
  @ledger.ValidatorInputs::new(
    dataset_id=view.dataset_id() catch { e => raise Invalid("\{e}") },
    source_snapshot_id=view.snapshot_id() catch { e => raise Invalid("\{e}") },
    analysis_key=match json_string_field(view.manifest(), "analysis_key") {
      Some(text) => text
      _ => ""
    },
    candidate_evidence~,
    evidence_candidate=cited_analyzer_records(state, view, db),
    source_paths=source_paths_of(view),
    artifacts=cited_artifacts(state, ledger),
  )
}

///|
fn require_ledger(ledger : String?) -> String raise CliError {
  match ledger {
    Some(value) => value
    None => raise Usage("ledger: --ledger is required")
  }
}

///|
fn run_ledger(
  action : String,
  db : String,
  out : String?,
  ledger_arg : String?,
  id : String?,
  state_text : String?,
  note : String?,
  input : String?,
  kind_text : String?,
  limit : Int32,
  cursor : String?,
  max_output_bytes : Int32?,
) -> String raise CliError {
  match action {
    "init" => {
      let destination = match out {
        Some(path) => path
        None => raise Usage("ledger init: --out is required")
      }
      let (db_path, ledger_path) = ledger_paths(db, destination)
      if @fs.path_exists(ledger_path) {
        let existing = @fs.read_dir(ledger_path) catch {
          _ => raise Unreadable("cannot read " + ledger_path)
        }
        if existing.length() > 0 {
          raise Usage(
            "the ledger already exists and is not empty: " + ledger_path,
          )
        }
      }
      let view = read_metadata(db_path)
      let meta = ledger_meta_of_db(db_path, view)
      ledger_mkdir_p(ledger_path + "/events")
      ledger_mkdir_p(ledger_path + "/artifacts")
      write_exclusive(
        ledger_path + "/ledger.json",
        @ledger.ledger_meta_json(meta).stringify(indent=2) + "\n",
      )
      let report : Map[String, Json] = Map([])
      report["schema"] = Json::string("rille.ledger-init/1")
      report["ledger"] = Json::string(ledger_path)
      report["dataset"] = Json::string(meta.dataset_id)
      report["source_snapshot"] = Json::string(meta.source_snapshot_id)
      report["analysis_key"] = Json::string(meta.analysis_key)
      report["events"] = Json::number(0)
      Json::object(report).stringify() + "\n"
    }
    "annotate" => {
      let ledger_path = require_ledger(ledger_arg)
      let candidate = match id {
        Some(value) => value
        None => raise Usage("ledger annotate: --id is required")
      }
      let investigation = match state_text {
        Some(text) =>
          match @ledger.InvestigationState::parse(text) {
            Some(value) => value
            None => raise Usage("ledger annotate: unknown state " + text)
          }
        None => raise Usage("ledger annotate: --state is required")
      }
      append_ledger(db, ledger_path, state => {
        @ledger.annotation_event(
          state,
          @ledger.Annotation::new(
            candidate~,
            state=investigation,
            note=note.unwrap_or(""),
          ),
        ) catch {
          e => raise Invalid("\{e}")
        }
      })
    }
    "claim" | "record" | "decide" => {
      let ledger_path = require_ledger(ledger_arg)
      let path = match input {
        Some(value) => value
        None => raise Usage("ledger \{action}: --input is required")
      }
      let json = read_json_file(path)
      append_ledger(db, ledger_path, state => {
        let event = if action == "claim" {
          let claim = @ledger.claim_of_json(json) catch {
            e => raise Invalid("\{path}: \{e}")
          }
          @ledger.claim_event(state, claim) catch {
            e => raise Invalid("\{e}")
          }
        } else if action == "record" {
          let evidence = @ledger.evidence_of_json(json) catch {
            e => raise Invalid("\{path}: \{e}")
          }
          @ledger.evidence_event(state, evidence) catch {
            e => raise Invalid("\{e}")
          }
        } else {
          let decision = @ledger.decision_of_json(json) catch {
            e => raise Invalid("\{path}: \{e}")
          }
          @ledger.decision_event(state, decision) catch {
            e => raise Invalid("\{e}")
          }
        }
        event
      })
    }
    "query" => {
      let ledger_path = require_ledger(ledger_arg)
      let (state, view) = read_ledger(db, ledger_path)
      // A query never reports a ledger whose references do not hold against
      // this dataset; the scope is the same validator the append path uses.
      validate_external(state, view, db, ledger_path)
      let candidates : Array[String] = []
      for candidate in view.candidates() {
        match json_string_field(candidate, "id") {
          Some(text) => candidates.push(text)
          None => ()
        }
      }
      let filter_state = match state_text {
        Some(text) =>
          match @ledger.InvestigationState::parse(text) {
            Some(value) => Some(value)
            None => raise Usage("ledger query: unknown state " + text)
          }
        None => None
      }
      let filter_kind = match kind_text {
        Some(text) =>
          match @ledger.ClaimKind::parse(text) {
            Some(value) => Some(value)
            None => raise Usage("ledger query: unknown kind " + text)
          }
        None => None
      }
      let query = @ledger.LedgerQuery::new(
        state=filter_state,
        kind=filter_kind,
        id~,
        limit~,
        cursor~,
        max_output_bytes~,
      )
      let document = @ledger.query_ledger(
        state,
        candidates,
        query,
        state.meta.dataset_id,
      ) catch {
        e => raise Invalid("\{e}")
      }
      document.stringify() + "\n"
    }
    "validate" => {
      let ledger_path = require_ledger(ledger_arg)
      // The explicit validator also checks the stored dataset itself, not only
      // the references the ledger makes to it.
      let (_, dataset_errors) = read_validated(db)
      if dataset_errors.length() > 0 {
        raise Invalid(
          "the dataset does not validate: " + dataset_errors.join("; "),
        )
      }
      let (state, view) = read_ledger(db, ledger_path)
      let inputs = validator_inputs(state, view, db, ledger_path)
      let problems = @ledger.validate_ledger(state, inputs)
      let report : Map[String, Json] = Map([])
      report["schema"] = Json::string("rille.ledger-validate/1")
      report["ledger"] = Json::string(ledger_path)
      report["dataset"] = Json::string(state.meta.dataset_id)
      report["events"] = Json::number(state.events.length().to_double())
      report["ok"] = Json::boolean(problems.length() == 0)
      report["errors"] = Json::array(problems.map(Json::string))
      if problems.length() > 0 {
        raise Invalid("the ledger failed validation: " + problems.join("; "))
      }
      Json::object(report).stringify() + "\n"
    }
    other => raise Usage("ledger: unknown action \{other}")
  }
}
