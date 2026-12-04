// Strict decoding and validation of a stored `rille.analysis/2` dataset.
//
// Three scopes are kept apart: metadata (manifest plus the records a query
// needs), one artifact (exact bytes against its reference), and the whole
// dataset (every artifact, every cross-reference, every statistic). A query
// that only read metadata never claims full validation.
//
// The decoders here collect every problem instead of defaulting a required
// field: an absent or mistyped field is an error, never an empty value.

///|
fn note(errors : Array[String], message : String) -> Unit {
  errors.push(message)
}

///|
fn as_object(
  json : Json,
  what : String,
  errors : Array[String],
) -> Map[String, Json] {
  match json {
    Json::Object(map) => map
    _ => {
      note(errors, what + " is not an object")
      Map([])
    }
  }
}

///|
fn cfg_string(
  map : Map[String, Json],
  key : String,
  errors : Array[String],
) -> String {
  match map.get(key) {
    Some(Json::String(value)) => value
    Some(_) => {
      note(errors, "`" + key + "` is not a string")
      ""
    }
    None => {
      note(errors, "missing `" + key + "`")
      ""
    }
  }
}

///|
fn cfg_opt_string(
  map : Map[String, Json],
  key : String,
  errors : Array[String],
) -> String? {
  match map.get(key) {
    Some(Json::String(value)) => Some(value)
    Some(Json::Null) => None
    Some(_) => {
      note(errors, "`" + key + "` is not a string")
      None
    }
    None => None
  }
}

///|
fn cfg_int(
  map : Map[String, Json],
  key : String,
  errors : Array[String],
) -> Int32 {
  match map.get(key) {
    Some(Json::Number(value, ..)) =>
      if value < 0.0 {
        note(errors, "`" + key + "` is negative")
        0
      } else {
        value.to_int()
      }
    Some(_) => {
      note(errors, "`" + key + "` is not a number")
      0
    }
    None => {
      note(errors, "missing `" + key + "`")
      0
    }
  }
}

///|
fn cfg_array(
  map : Map[String, Json],
  key : String,
  errors : Array[String],
) -> Array[Json] {
  match map.get(key) {
    Some(Json::Array(values)) => values
    Some(_) => {
      note(errors, "`" + key + "` is not an array")
      []
    }
    None => {
      note(errors, "missing `" + key + "`")
      []
    }
  }
}

///|
fn string_array(
  values : Array[Json],
  what : String,
  errors : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  for value in values {
    match value {
      Json::String(text) => out.push(text)
      _ => note(errors, what + " is not a string")
    }
  }
  out
}

///|
/// A normalized relative path: no absolute prefix, no `..`, no empty segment.
pub fn is_normalized_path(path : String) -> Bool {
  if path == "" || path.has_prefix("/") || path.contains("\\") {
    return false
  }
  for segment in path.split("/") {
    if segment == "" || segment == "." || segment == ".." {
      return false
    }
  }
  true
}

///|
fn declaration_of_json(
  json : Json,
  errors : Array[String],
) -> @inventory.DeclarationId {
  let map = as_object(json, "a declaration", errors)
  let kind = match cfg_string(map, "kind", errors) {
    "fn" => @inventory.DeclarationKind::Free
    "method" => @inventory.DeclarationKind::Inherent
    "impl" => @inventory.DeclarationKind::TraitImpl
    other => {
      note(errors, "unknown declaration kind `" + other + "`")
      @inventory.DeclarationKind::Free
    }
  }
  let (line, column) = match map.get("start") {
    Some(Json::Array([Json::Number(a, ..), Json::Number(b, ..)])) =>
      (a.to_int(), b.to_int())
    _ => {
      note(errors, "a declaration start is not two numbers")
      (0, 0)
    }
  }
  @inventory.DeclarationId::new(
    package_path=cfg_string(map, "package", errors),
    file=cfg_string(map, "file", errors),
    kind~,
    owner=cfg_string(map, "owner", errors),
    name=cfg_string(map, "name", errors),
    start_line=line,
    start_col=column,
  )
}

///|
fn commit_of_json(
  map : Map[String, Json],
  key : String,
  errors : Array[String],
) -> @graph.Commit {
  match map.get(key) {
    Some(Json::String(hash)) => @graph.Commit::Known(hash)
    Some(Json::Null) =>
      @graph.Commit::Unknown(
        reason=cfg_opt_string(map, key + "_unknown", errors).unwrap_or(
          "unknown",
        ),
      )
    Some(_) => {
      note(errors, "`" + key + "` is not a commit")
      @graph.Commit::Unknown(reason="invalid")
    }
    None => {
      note(errors, "missing `" + key + "`")
      @graph.Commit::Unknown(reason="missing")
    }
  }
}

///|
/// Decodes an analysis configuration. Every field that feeds its identity is
/// required; a missing or mistyped field is recorded as an error.
pub fn configuration_of_json(
  json : Json,
  errors : Array[String],
) -> AnalysisConfiguration {
  let map = as_object(json, "the analysis configuration", errors)
  let rules : Array[RuleConfig] = []
  for value in cfg_array(map, "rules", errors) {
    let rule = as_object(value, "a rule", errors)
    rules.push(
      RuleConfig::new(
        id=cfg_string(rule, "id", errors),
        version=cfg_string(rule, "version", errors),
      ),
    )
  }
  let semantic = match map.get("semantic_model") {
    Some(value) => as_object(value, "the semantic model", errors)
    None => {
      note(errors, "missing `semantic_model`")
      Map([])
    }
  }
  let scope = match map.get("scope") {
    Some(value) => as_object(value, "the configuration scope", errors)
    None => {
      note(errors, "missing `scope`")
      Map([])
    }
  }
  let declarations : Array[@inventory.DeclarationId] = []
  for value in cfg_array(map, "declarations", errors) {
    declarations.push(declaration_of_json(value, errors))
  }
  AnalysisConfiguration::new(
    schema=cfg_string(map, "schema", errors),
    analyzer_version=cfg_string(map, "analyzer_version", errors),
    analyzer_commit=commit_of_json(map, "analyzer_commit", errors),
    target=cfg_string(map, "target", errors),
    profile=cfg_string(map, "profile", errors),
    finding_scope=cfg_string(map, "finding_scope", errors),
    depth=cfg_int(map, "depth", errors),
    rules~,
    semantic_model_version=cfg_string(semantic, "version", errors),
    semantic_max_variables=cfg_int(semantic, "max_variables", errors),
    semantic_evaluation_budget=cfg_int(semantic, "evaluation_budget", errors),
    scope_packages=string_array(
      cfg_array(scope, "packages", errors),
      "a package selector",
      errors,
    ),
    scope_files=string_array(
      cfg_array(scope, "files", errors),
      "a file selector",
      errors,
    ),
    scope_entries=string_array(
      cfg_array(scope, "entries", errors),
      "an entry selector",
      errors,
    ),
    scope_declarations=declarations,
  )
}

///|
/// Decodes one artifact reference. A missing mandatory field records an error
/// and yields a reference that cannot match any file.
pub fn artifact_ref_of_json(json : Json, errors : Array[String]) -> ArtifactRef {
  let map = as_object(json, "an artifact reference", errors)
  let records = match map.get("records") {
    Some(Json::Number(value, ..)) =>
      if value < 0.0 {
        note(errors, "an artifact record count is negative")
        None
      } else {
        Some(value.to_int())
      }
    Some(_) => {
      note(errors, "artifact `records` is not a number")
      None
    }
    None => None
  }
  {
    path: cfg_string(map, "path", errors),
    kind: cfg_string(map, "kind", errors),
    owner: cfg_opt_string(map, "owner", errors),
    bytes: cfg_int(map, "bytes", errors),
    sha256: cfg_string(map, "sha256", errors),
    records,
  }
}

///|
/// The manifest as data. Source inputs and the configuration are decoded
/// into the same types the writer used, so identity is recomputed from
/// them rather than trusted.
pub struct StoredManifest {
  analysis_key : String
  dataset_id : String
  source_snapshot_id : String
  source_inputs : @inventory.SourceInputManifest
  configuration : AnalysisConfiguration
  refs : Array[ArtifactRef]
  statistics : Json
  record_counts : Map[String, Int32]
  completion_status : String
}

///|
pub fn stored_manifest(json : Json, errors : Array[String]) -> StoredManifest? {
  let map = as_object(json, "the manifest", errors)
  let schema = cfg_string(map, "schema", errors)
  if schema != "rille.analysis/2" {
    note(
      errors,
      "unsupported dataset schema `" +
      schema +
      "`; this release reads rille.analysis/2 only",
    )
    return None
  }
  let source_inputs = match map.get("source_inputs") {
    Some(value) =>
      try @inventory.SourceInputManifest::from_json(value) catch {
        e => {
          note(errors, "source inputs: \{e}")
          None
        }
      } noraise {
        inputs => Some(inputs)
      }
    None => {
      note(errors, "missing `source_inputs`")
      None
    }
  }
  let configuration = configuration_of_json(
    map.get("analysis_configuration").unwrap_or(Json::null()),
    errors,
  )
  let refs : Array[ArtifactRef] = []
  for value in cfg_array(map, "artifacts", errors) {
    refs.push(artifact_ref_of_json(value, errors))
  }
  let counts_map = match map.get("record_counts") {
    Some(value) => as_object(value, "record counts", errors)
    None => {
      note(errors, "missing `record_counts`")
      Map([])
    }
  }
  let record_counts : Map[String, Int32] = Map([])
  for key, value in counts_map {
    match value {
      Json::Number(number, ..) =>
        if number < 0.0 {
          note(errors, "record count `" + key + "` is negative")
        } else {
          record_counts[key] = number.to_int()
        }
      _ => note(errors, "record count `" + key + "` is not a number")
    }
  }
  match source_inputs {
    None => None
    Some(inputs) =>
      Some({
        analysis_key: cfg_string(map, "analysis_key", errors),
        dataset_id: cfg_string(map, "dataset_id", errors),
        source_snapshot_id: cfg_string(map, "source_snapshot_id", errors),
        source_inputs: inputs,
        configuration,
        refs,
        statistics: map.get("statistics").unwrap_or(Json::null()),
        record_counts,
        completion_status: cfg_string(map, "completion_status", errors),
      })
  }
}

///|
/// Metadata-level validation: identity, artifact references and the loaded
/// metadata records. It never claims to have checked unread payloads.
pub fn validate_metadata(view : DatasetView) -> Array[String] {
  let errors : Array[String] = []
  let stored = match stored_manifest(view.manifest(), errors) {
    Some(stored) => stored
    None => return errors
  }
  if errors.length() > 0 {
    return errors
  }
  let key = analysis_key(stored.source_inputs.id(), stored.configuration.id())
  if key != stored.analysis_key {
    note(errors, "the analysis key does not match its inputs")
  }
  if dataset_revision(stored.analysis_key, stored.refs) != stored.dataset_id {
    note(errors, "the dataset id does not match its artifacts")
  }
  // The manifest's redundant identity and configuration fields must agree with
  // the decoded source inputs and configuration, which are the authority.
  let inputs_id = stored.source_inputs.id()
  if stored.source_snapshot_id != inputs_id {
    note(errors, "the source_snapshot_id does not match the source inputs")
  }
  let manifest = as_object(view.manifest(), "the manifest", errors)
  match manifest.get("snapshot") {
    Some(snapshot) =>
      match as_object(snapshot, "the snapshot", errors).get("id") {
        Some(Json::String(id)) =>
          if id != inputs_id {
            note(errors, "the snapshot id does not match the source inputs")
          }
        _ => note(errors, "the snapshot has no id")
      }
    None => note(errors, "the manifest has no snapshot")
  }
  match manifest.get("profile") {
    Some(Json::String(profile)) =>
      if profile != stored.configuration.profile() {
        note(errors, "the profile does not match the configuration")
      }
    _ => note(errors, "the manifest has no profile")
  }
  match manifest.get("findings_scope") {
    Some(Json::String(scope)) =>
      if scope != stored.configuration.finding_scope() {
        note(errors, "the findings_scope does not match the configuration")
      }
    _ => note(errors, "the manifest has no findings_scope")
  }
  let paths : Map[String, Unit] = Map([])
  for item in stored.refs {
    if !is_normalized_path(item.path) {
      note(errors, "artifact path `" + item.path + "` is not normalized")
    }
    if item.path == "manifest.json" {
      note(errors, "the manifest may not be its own artifact")
    }
    if paths.contains(item.path) {
      note(errors, "duplicate artifact path `" + item.path + "`")
    }
    paths[item.path] = ()
    if item.kind == "graph" && item.owner is None {
      note(errors, "graph artifact `" + item.path + "` has no entry owner")
    }
    if item.kind == "evidence" && item.owner is None {
      note(errors, "evidence artifact `" + item.path + "` has no owner")
    }
  }
  let candidates : Map[String, Unit] = Map([])
  for candidate in view.candidates() {
    let map = as_object(candidate, "a candidate", errors)
    let id = match map.get("id") {
      Some(Json::String(value)) => value
      _ => ""
    }
    if id == "" {
      note(errors, "a candidate has no id")
      continue
    }
    if candidates.contains(id) {
      note(errors, "duplicate candidate `" + id + "`")
    }
    candidates[id] = ()
    match map.get("snapshot") {
      Some(Json::String(snapshot)) =>
        if snapshot != stored.source_snapshot_id {
          note(errors, "candidate `" + id + "` belongs to another snapshot")
        }
      _ => note(errors, "candidate `" + id + "` has no snapshot")
    }
    if map.get("transformation") is Some(Json::Null) {
      match map.get("transformation_correctness") {
        Some(Json::Object(correctness)) =>
          match correctness.get("judgment") {
            Some(Json::String("proven")) =>
              note(
                errors,
                "candidate `" +
                id +
                "` claims transformation correctness without a transformation",
              )
            _ => ()
          }
        _ => ()
      }
    }
  }
  match stored.record_counts.get("candidates") {
    Some(expected) =>
      if expected != view.candidates().length() {
        note(errors, "the candidate record count does not match the records")
      }
    None => note(errors, "record_counts has no candidate count")
  }
  errors
}

///|
/// One artifact against its reference: exact bytes and record count.
pub fn validate_artifact(
  artifact : ArtifactRef,
  text : String,
) -> Array[String] {
  let errors : Array[String] = []
  let bytes = @utf8.encode(text).length()
  if bytes != artifact.bytes {
    note(
      errors,
      artifact.path +
      ": " +
      bytes.to_string() +
      " bytes, the manifest says " +
      artifact.bytes.to_string(),
    )
  }
  if @inventory.digest_text(text) != artifact.sha256 {
    note(errors, artifact.path + ": the content digest does not match")
  }
  match artifact.records {
    Some(expected) =>
      if !artifact.path.has_suffix(".jsonl") {
        note(errors, artifact.path + ": a record count on a non-JSONL file")
      } else if jsonl_record_count(text) != expected {
        note(errors, artifact.path + ": the record count does not match")
      }
    None =>
      if artifact.path.has_suffix(".jsonl") {
        note(errors, artifact.path + ": a JSONL file has no record count")
      }
  }
  errors
}

///|
/// A decoded entry: its exact declaration, depth and optional graph artifact
/// path. Every occurrence reference is verified against it, never by display.
priv struct ValidatedEntry {
  declaration : @inventory.DeclarationId
  depth : Int32
  graph_path : String?
}

///|
/// A decoded graph: its nodes by id, for verifying occurrence references.
priv struct ValidatedGraph {
  nodes : Map[String, Json]
}

///|
fn full_package_of(module_name : String, relative : String) -> String {
  if relative == "" {
    module_name
  } else {
    module_name + "/" + relative
  }
}

///|
/// Whether a node's serialized span equals an occurrence's serialized span.
fn node_span_matches(node : Json, span : Json) -> Bool {
  match (node, span) {
    (Json::Object(n), Json::Object(s)) =>
      match n.get("span") {
        Some(Json::Object(nspan)) =>
          nspan.get("file") == s.get("file") &&
          nspan.get("start") == s.get("start") &&
          nspan.get("end") == s.get("end")
        _ => false
      }
    _ => false
  }
}

///|
/// The full `package::name#path` site of a serialized occurrence site, as the
/// graph writes it. The occurrence stores the module-relative package; the
/// graph stores the full package.
fn occurrence_full_site(module_name : String, site : Json) -> String? {
  match site {
    Json::Object(s) => {
      let relative = match s.get("package") {
        Some(Json::String(value)) => value
        _ => ""
      }
      let function = match s.get("function") {
        Some(Json::String(value)) => value
        _ => ""
      }
      let path = match s.get("path") {
        Some(Json::String(value)) => value
        _ => ""
      }
      let body = full_package_of(module_name, relative) + "::" + function
      Some(if path == "" { body } else { body + "#" + path })
    }
    _ => None
  }
}

///|
/// The relation of a candidate's unresolved occurrences, shared by full
/// validation and every reader of candidates: a present field is
/// well-formed, only a site without a declaration carries one, and an
/// occurrence's site names that occurrence itself. A site without the field,
/// as every site before it existed, passes. Each message completes
/// "candidate `id` ...".
fn unresolved_relation_errors(candidate : Json) -> Array[String] {
  let out : Array[String] = []
  let push = (message : String) => {
    if !out.contains(message) {
      out.push(message)
    }
  }
  let check_site = (site : Json) => {
    match decode_unresolved(site) {
      Err(_) => push("has a malformed unresolved occurrence")
      Ok(Some(_)) if !(json_field(site, "declaration") is Some(Json::Null)) =>
        push("has an owned site that names an unresolved occurrence")
      _ => ()
    }
  }
  match json_field(candidate, "sites") {
    Some(Json::Array(items)) =>
      for site in items {
        check_site(site)
      }
    _ => ()
  }
  match json_field(candidate, "occurrences") {
    Some(Json::Array(items)) =>
      for o in items {
        let site = json_field(o, "site").unwrap_or(Json::null())
        check_site(site)
        match decode_unresolved(site) {
          Ok(Some((entry, node))) => {
            let own_entry = match json_field(o, "entry") {
              Some(e) =>
                match json_field(e, "entry_id") {
                  Some(Json::String(value)) => value
                  _ => ""
                }
              None => ""
            }
            let own_node = match json_field(o, "node") {
              Some(Json::String(value)) => value
              _ => ""
            }
            if entry != own_entry || node != own_node {
              push("has an unresolved site that names another occurrence")
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// Full validation: every listed artifact, every cross-reference and every
/// statistic. `files` holds the text of every file the caller read; nothing is
/// assumed about payloads that were not read.
pub fn validate_full(
  view : DatasetView,
  files : Map[String, String],
) -> Array[String] {
  let errors = validate_metadata(view)
  let stored = match stored_manifest(view.manifest(), errors) {
    Some(stored) => stored
    None => return errors
  }
  // Every artifact is present, exact, and nothing else is stored.
  let expected : Map[String, Unit] = Map([])
  expected["manifest.json"] = ()
  for item in stored.refs {
    expected[item.path] = ()
    match files.get(item.path) {
      Some(text) =>
        for message in validate_artifact(item, text) {
          errors.push(message)
        }
      None => errors.push("missing artifact `" + item.path + "`")
    }
  }
  for path, _ in files {
    if !expected.contains(path) {
      errors.push("unexpected managed file `" + path + "`")
    }
  }
  // Candidates, entries and evidence, by exact identity.
  let candidate_ids : Map[String, Unit] = Map([])
  let candidate_judgments : Map[String, Int32] = Map([])
  for candidate in view.candidates() {
    let map = match candidate {
      Json::Object(map) => map
      _ => Map([])
    }
    let id = match map.get("id") {
      Some(Json::String(value)) => value
      _ => ""
    }
    if id != "" {
      candidate_ids[id] = ()
    }
    let judgment = match map.get("obligation_status") {
      Some(Json::Object(status)) =>
        match status.get("judgment") {
          Some(Json::String(value)) => value
          _ => ""
        }
      _ => ""
    }
    candidate_judgments[judgment] = candidate_judgments
      .get(judgment)
      .unwrap_or(0) +
      1
  }
  let entry_ids : Map[String, Unit] = Map([])
  let entry_records : Map[String, ValidatedEntry] = Map([])
  let status_counts : Map[String, Int32] = Map([])
  // A candidate in the evidence profile has its own evidence artifact, even
  // when the record count is zero: an absent file and an empty set differ.
  // The profile is decoded from the analysis configuration, never read from
  // the unchecked top-level field: a tampered top-level profile must not
  // change which evidence artifacts are required.
  let evidence_profile = stored.configuration.profile() == "evidence"
  if evidence_profile {
    let owned : Map[String, Unit] = Map([])
    for item in stored.refs {
      if item.kind == "evidence" {
        match item.owner {
          Some(owner) => owned[owner] = ()
          None => ()
        }
      }
    }
    for candidate in view.candidates() {
      let map = match candidate {
        Json::Object(map) => map
        _ => Map([])
      }
      match map.get("id") {
        Some(Json::String(id)) =>
          if !owned.contains(id) {
            errors.push("candidate `" + id + "` has no evidence artifact")
          }
        _ => ()
      }
    }
  }
  let entry_declarations : Array[@inventory.DeclarationId] = []
  for entry in view.entries() {
    let map = as_object(entry, "an entry record", errors)
    let entry_object = as_object(
      map.get("entry").unwrap_or(Json::null()),
      "an entry reference",
      errors,
    )
    let id = cfg_string(entry_object, "entry_id", errors)
    if id == "" {
      continue
    }
    if entry_ids.contains(id) {
      errors.push("duplicate entry `" + id + "`")
    }
    entry_ids[id] = ()
    let status = cfg_string(map, "status", errors)
    status_counts[status] = status_counts.get(status).unwrap_or(0) + 1
    let declaration = declaration_of_json(
      entry_object.get("declaration").unwrap_or(Json::null()),
      errors,
    )
    let depth = cfg_int(entry_object, "depth", errors)
    // The serialized entry id is derived from the exact declaration and depth.
    let recomputed = EntryRef::new(
      entry=@scan.EntryId::new(declaration~, depth~),
    ).serialized_id()
    if recomputed != id {
      errors.push("entry `" + id + "` does not match its declaration and depth")
    }
    let graph_path : String? = match map.get("graph") {
      Some(Json::String(path)) => {
        let mut found = false
        for item in stored.refs {
          if item.path == path {
            found = true
            if item.kind != "graph" {
              errors.push("entry `" + id + "` refers to a non-graph artifact")
            }
            if item.owner != Some(id) {
              errors.push("graph `" + path + "` is not owned by its entry")
            }
          }
        }
        if !found {
          errors.push("entry `" + id + "` refers to a missing graph artifact")
        }
        Some(path)
      }
      Some(Json::Null) | None => None
      _ => {
        errors.push("entry `" + id + "` has a malformed graph reference")
        None
      }
    }
    entry_records[id] = { declaration, depth, graph_path, }
    entry_declarations.push(declaration)
    // Per-stage coverage is optional (older datasets have none); when present
    // it names each known stage once with a known status and string reasons.
    match map.get("stages") {
      None => ()
      Some(Json::Object(stages)) =>
        for name, stage in stages {
          if !["structural", "resolution", "semantic"].contains(name) {
            errors.push(
              "entry `" + id + "` has an unknown stage `" + name + "`",
            )
          }
          let fields = as_object(stage, "an entry stage", errors)
          match fields.get("status") {
            Some(Json::String(text)) =>
              if !["complete", "partial", "failed", "not_run", "not_requested"].contains(
                  text,
                ) {
                errors.push(
                  "entry `" +
                  id +
                  "` stage `" +
                  name +
                  "` has an unknown status",
                )
              }
            _ =>
              errors.push(
                "entry `" + id + "` stage `" + name + "` has no status",
              )
          }
          match fields.get("reasons") {
            Some(Json::Array(reasons)) =>
              if !reasons.iter().all(r => r is Json::String(_)) {
                errors.push(
                  "entry `" +
                  id +
                  "` stage `" +
                  name +
                  "` has a non-string reason",
                )
              }
            _ =>
              errors.push(
                "entry `" + id + "` stage `" + name + "` has no reasons",
              )
          }
        }
      Some(_) => errors.push("entry `" + id + "` has malformed stages")
    }
  }
  // The selection is recorded independently of the entries: every selected
  // declaration has exactly one entry record, and no record is unselected.
  let selected_count : Map[@inventory.DeclarationId, Int32] = Map([])
  for declaration in stored.configuration.scope_declarations() {
    selected_count[declaration] = selected_count.get(declaration).unwrap_or(0) +
      1
  }
  let record_count : Map[@inventory.DeclarationId, Int32] = Map([])
  for declaration in entry_declarations {
    record_count[declaration] = record_count.get(declaration).unwrap_or(0) + 1
  }
  for declaration, count in selected_count {
    if count > 1 {
      errors.push("the selection names `" + declaration.canonical() + "` twice")
    }
    match record_count.get(declaration) {
      Some(1) => ()
      Some(_) =>
        errors.push(
          "the selected declaration `" +
          declaration.canonical() +
          "` has more than one entry record",
        )
      None =>
        errors.push(
          "the selected declaration `" +
          declaration.canonical() +
          "` has no entry record",
        )
    }
  }
  for declaration, _ in record_count {
    if !selected_count.contains(declaration) {
      errors.push(
        "the entry record for `" +
        declaration.canonical() +
        "` is not in the selection",
      )
    }
  }
  let evidence_counts : Map[String, Int32] = Map([])
  let graph_records : Map[String, ValidatedGraph] = Map([])
  let candidate_json : Map[String, Json] = Map([])
  for candidate in view.candidates() {
    match json_field(candidate, "id") {
      Some(Json::String(id)) => candidate_json[id] = candidate
      _ => ()
    }
  }
  let subject_snapshot = match
    json_field(at(view.manifest(), "snapshot"), "id") {
    Some(Json::String(text)) => text
    _ => ""
  }
  let subject_target = manifest_target(view.manifest())
  for item in stored.refs {
    if item.kind == "evidence" {
      let text = files.get(item.path).unwrap_or("")
      let owner = item.owner.unwrap_or("")
      let records = parse_jsonl(text) catch {
        _ => {
          errors.push(item.path + ": invalid JSON Lines")
          []
        }
      }
      for record in records {
        let map = match record {
          Json::Object(map) => map
          _ => Map([])
        }
        let candidate = match map.get("candidate") {
          Some(Json::String(value)) => value
          _ => ""
        }
        if !candidate_ids.contains(candidate) {
          errors.push(item.path + ": evidence names an unknown candidate")
        }
        if candidate != "" && owner != candidate {
          errors.push(item.path + ": evidence belongs to another candidate")
        }
        match map.get("dataset") {
          Some(Json::String(value)) =>
            if value != stored.analysis_key {
              errors.push(item.path + ": evidence belongs to another analysis")
            }
          _ => errors.push(item.path + ": evidence has no analysis key")
        }
        let judgment = match map.get("judgment") {
          Some(Json::Object(value)) =>
            match value.get("judgment") {
              Some(Json::String(text)) => text
              _ => ""
            }
          _ => ""
        }
        evidence_counts[judgment] = evidence_counts.get(judgment).unwrap_or(0) +
          1
        // A typed subject, when present, must decode completely and name
        // only this candidate's exact sites in this snapshot and target.
        match candidate_json.get(candidate) {
          Some(owner_json) =>
            match
              decode_evidence_subject(
                record,
                owner_json,
                source_snapshot=subject_snapshot,
                target=subject_target,
                what=item.path,
              ) {
              Ok(_) => ()
              Err(message) => errors.push(message)
            }
          None => ()
        }
      }
      // The same exact reader every consumer uses must accept the artifact,
      // so validation never passes a record set the ledger or the rewrite
      // plan would refuse (a model bound to another snapshot or target, a
      // malformed judgment, a missing or duplicate declared id).
      if candidate_ids.contains(owner) {
        let io = QueryIo::new(loader=path => {
          match files.get(path) {
            Some(text) => text
            None => raise InvalidJson(message="\{path} was not loaded")
          }
        })
        ignore(view.candidate_evidence(id=owner, io~)) catch {
          e => errors.push(item.path + ": \{e}")
        }
      }
    }
    if item.kind == "graph" {
      let text = files.get(item.path).unwrap_or("")
      let graph = parse_json(text) catch {
        _ => {
          errors.push(item.path + ": invalid JSON")
          Json::null()
        }
      }
      let map = as_object(graph, item.path, errors)
      match map.get("schema") {
        Some(Json::String("rille.graph/1")) => ()
        _ => errors.push(item.path + ": not a rille.graph/1 document")
      }
      let owner = item.owner.unwrap_or("")
      let package_path = cfg_string(map, "package", errors)
      let target = cfg_string(map, "target", errors)
      let depth = cfg_int(map, "depth", errors)
      let root = cfg_string(map, "root", errors)
      match entry_records.get(owner) {
        Some(entry) => {
          match map.get("entry") {
            Some(Json::String(name)) =>
              if name != entry.declaration.display_name() {
                errors.push(item.path + ": the graph belongs to another entry")
              }
            _ => errors.push(item.path + ": the graph has no entry name")
          }
          if depth != entry.depth {
            errors.push(
              item.path + ": the graph depth does not match its entry",
            )
          }
          if target != stored.configuration.target() {
            errors.push(
              item.path + ": the graph target does not match the configuration",
            )
          }
          let full_package = full_package_of(
            stored.source_inputs.module_name(),
            entry.declaration.package_path(),
          )
          if package_path != full_package {
            errors.push(
              item.path + ": the graph package does not match its entry",
            )
          }
        }
        None => errors.push(item.path + ": the graph owner is not an entry")
      }
      let nodes = match map.get("nodes") {
        Some(Json::Array(values)) => values
        _ => []
      }
      let nodes_map : Map[String, Json] = Map([])
      for node in nodes {
        match node {
          Json::Object(value) =>
            match value.get("id") {
              Some(Json::String(id)) => {
                if nodes_map.contains(id) {
                  errors.push(item.path + ": duplicate node `" + id + "`")
                }
                nodes_map[id] = Json::object(value)
              }
              _ => errors.push(item.path + ": a node has no id")
            }
          _ => errors.push(item.path + ": a node is not an object")
        }
      }
      for node in nodes {
        match node {
          Json::Object(value) =>
            match value.get("edges") {
              Some(Json::Array(edges)) =>
                for edge in edges {
                  match edge {
                    Json::Object(fields) =>
                      match fields.get("to") {
                        Some(Json::String(target)) =>
                          if !nodes_map.contains(target) {
                            errors.push(
                              item.path + ": an edge points at a missing node",
                            )
                          }
                        _ => errors.push(item.path + ": an edge has no target")
                      }
                    _ => errors.push(item.path + ": an edge is not an object")
                  }
                }
              Some(_) => errors.push(item.path + ": edges is not an array")
              None => ()
            }
          _ => ()
        }
      }
      if root != "" && !nodes_map.contains(root) {
        errors.push(item.path + ": the root node is missing")
      }
      graph_records[owner] = { nodes: nodes_map, }
    }
  }
  // Every occurrence reference is verified against the exact entry and graph.
  for candidate in view.candidates() {
    let map = match candidate {
      Json::Object(map) => map
      _ => Map([])
    }
    let id = match map.get("id") {
      Some(Json::String(value)) => value
      _ => ""
    }
    // The sites and the occurrences describe each other exactly: every
    // occurrence's site, with its owning declaration, is one of the sites, and
    // every site is the site of at least one occurrence. The site objects are
    // compared whole, so a site id shared by two declarations stays two.
    let sites = match map.get("sites") {
      Some(Json::Array(items)) => items
      _ => []
    }
    let occurrence_sites = match map.get("occurrences") {
      Some(Json::Array(items)) =>
        items.filter_map(o => {
          match o {
            Json::Object(omap) => omap.get("site")
            _ => None
          }
        })
      _ => []
    }
    if occurrence_sites.iter().any(s => !sites.contains(s)) {
      errors.push(
        "candidate `" +
        id +
        "` has an occurrence whose site is not one of its sites",
      )
    }
    if sites.iter().any(s => !occurrence_sites.contains(s)) {
      errors.push("candidate `" + id + "` has a site with no occurrence")
    }
    for problem in unresolved_relation_errors(candidate) {
      errors.push("candidate `" + id + "` " + problem)
    }
    for occurrence in cfg_array(map, "occurrences", errors) {
      let omap = as_object(occurrence, "an occurrence", errors)
      let emap = as_object(
        omap.get("entry").unwrap_or(Json::null()),
        "an occurrence entry",
        errors,
      )
      let entry_id = cfg_string(emap, "entry_id", errors)
      let node = cfg_string(omap, "node", errors)
      match entry_records.get(entry_id) {
        None => errors.push("candidate `" + id + "` refers to an unknown entry")
        Some(entry) => {
          let declaration = declaration_of_json(
            emap.get("declaration").unwrap_or(Json::null()),
            errors,
          )
          if declaration != entry.declaration {
            errors.push(
              "candidate `" +
              id +
              "` has an occurrence whose declaration does not match its entry",
            )
          }
          let occ_depth = cfg_int(emap, "depth", errors)
          if occ_depth != entry.depth {
            errors.push(
              "candidate `" +
              id +
              "` has an occurrence whose depth does not match its entry",
            )
          }
          match entry.graph_path {
            None =>
              errors.push(
                "candidate `" + id + "` refers to an entry without a graph",
              )
            Some(_) =>
              match graph_records.get(entry_id) {
                None => ()
                Some(graph) =>
                  match graph.nodes.get(node) {
                    None =>
                      errors.push(
                        "candidate `" + id + "` refers to a missing node",
                      )
                    Some(node_json) => {
                      let span = omap.get("span").unwrap_or(Json::null())
                      if !node_span_matches(node_json, span) {
                        errors.push(
                          "candidate `" +
                          id +
                          "` has an occurrence whose span does not match its node",
                        )
                      }
                      let site = omap.get("site").unwrap_or(Json::null())
                      let node_site = match node_json {
                        Json::Object(n) => n.get("site")
                        _ => None
                      }
                      let expected_site = occurrence_full_site(
                        stored.source_inputs.module_name(),
                        site,
                      )
                      let site_agrees = match (node_site, expected_site) {
                        (Some(Json::String(actual)), Some(expected)) =>
                          actual == expected
                        _ => false
                      }
                      if !site_agrees {
                        errors.push(
                          "candidate `" +
                          id +
                          "` has an occurrence whose site does not match its node",
                        )
                      }
                    }
                  }
              }
          }
        }
      }
    }
  }
  // Statistics are derived, never trusted.
  let statistics = as_object(stored.statistics, "the statistics", errors)
  let check_stat = (key : String, expected : Int32) => {
    if cfg_int(statistics, key, errors) != expected {
      errors.push("statistics `" + key + "` does not match the records")
    }
  }
  check_stat("entries_total", view.entries().length())
  check_stat("entries_complete", status_counts.get("complete").unwrap_or(0))
  check_stat("entries_partial", status_counts.get("partial").unwrap_or(0))
  check_stat("entries_failed", status_counts.get("failed").unwrap_or(0))
  check_stat("entries_not_run", status_counts.get("not_run").unwrap_or(0))
  check_stat("deduplicated_candidates", view.candidates().length())
  check_stat(
    "candidates_proven",
    candidate_judgments.get("proven").unwrap_or(0),
  )
  check_stat(
    "candidates_refuted",
    candidate_judgments.get("refuted").unwrap_or(0),
  )
  check_stat(
    "candidates_unknown",
    candidate_judgments.get("unknown").unwrap_or(0),
  )
  check_stat("evidence_proven", evidence_counts.get("proven").unwrap_or(0))
  check_stat("evidence_refuted", evidence_counts.get("refuted").unwrap_or(0))
  check_stat("evidence_unknown", evidence_counts.get("unknown").unwrap_or(0))
  match stored.record_counts.get("entries") {
    Some(expected) =>
      if expected != view.entries().length() {
        errors.push("the entry record count does not match the records")
      }
    None => errors.push("record_counts has no entry count")
  }
  match stored.record_counts.get("evidence_records") {
    Some(expected) => {
      let mut actual = 0
      for item in stored.refs {
        if item.kind == "evidence" {
          actual += item.records.unwrap_or(0)
        }
      }
      if expected != actual {
        errors.push("the evidence record count does not match the artifacts")
      }
    }
    None => errors.push("record_counts has no evidence count")
  }
  // The statistics payload must agree with the manifest's copy.
  match files.get("statistics.json") {
    Some(text) => {
      let payload = as_object(
        parse_json(text) catch {
          _ => {
            errors.push("statistics.json: invalid JSON")
            Json::null()
          }
        },
        "the statistics payload",
        errors,
      )
      for key, value in payload {
        match value {
          Json::Number(number, ..) =>
            if cfg_int(statistics, key, errors) != number.to_int() {
              errors.push("statistics `" + key + "` does not match the payload")
            }
          _ => ()
        }
      }
    }
    None => ()
  }
  let any_failed = status_counts.get("failed").unwrap_or(0) > 0 ||
    status_counts.get("not_run").unwrap_or(0) > 0
  if stored.completion_status == "complete" && any_failed {
    errors.push("a dataset with failed entries may not be marked complete")
  }
  errors
}

///|
/// The metadata-only validation report.
pub fn report(errors : Array[String]) -> Json {
  let m : Map[String, Json] = Map([])
  m["ok"] = Json::boolean(errors.length() == 0)
  m["errors"] = Json::array(errors.map(Json::string))
  Json::object(m)
}
