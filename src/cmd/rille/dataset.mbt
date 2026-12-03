// The dataset boundary: the only place that writes or reads analysis
// artifacts. A scan writes only when `--out` is given; findings and inspect
// are read-only.

///|
fn mkdir_p(path : String) -> Unit raise CliError {
  if path == "" || @fs.path_exists(path) {
    return
  }
  match path.rev_find("/") {
    Some(i) if i > 0 => mkdir_p(path.clamped_view(end=i).to_owned())
    _ => ()
  }
  @fs.create_dir(path) catch {
    _ => raise Unreadable("cannot create the directory \{path}")
  }
}

///|
fn write_dataset(
  out : String,
  dataset : @dataset.Dataset,
) -> Unit raise CliError {
  if @fs.path_exists(out) {
    let existing = @fs.read_dir(out) catch {
      _ => raise Unreadable("cannot read the output directory " + out)
    }
    if existing.length() > 0 {
      raise Usage(
        "the output directory already exists and is not empty; choose a fresh path: " +
        out,
      )
    }
  }
  mkdir_p(out)
  for pair in dataset.files() {
    let (relative, text) = pair
    let path = out + "/" + relative
    match relative.rev_find("/") {
      Some(i) => mkdir_p(out + "/" + relative.clamped_view(end=i).to_owned())
      None => ()
    }
    @fs.write_string_to_file(path, text) catch {
      _ => raise Unreadable("cannot write \{path}")
    }
  }
}

///|
fn read_optional(path : String) -> String raise CliError {
  @fs.read_file_to_string(path) catch {
    _ => raise Unreadable("cannot read \{path}")
  }
}

///|
fn read_dir_map(
  dir : String,
  prefix : String,
) -> Map[String, String] raise CliError {
  let out : Map[String, String] = Map([])
  if !@fs.path_exists(dir) {
    return out
  }
  let names = @fs.read_dir(dir) catch {
    _ => raise Invalid("cannot read the directory " + dir)
  }
  for name in names {
    let text = @fs.read_file_to_string(dir + "/" + name) catch {
      _ => raise Unreadable("cannot read " + dir + "/" + name)
    }
    out[prefix + name] = text
  }
  out
}

///|
/// Reads a stored dataset's metadata: the manifest and the records every
/// query needs. Every metadata file is verified against its artifact reference
/// before it is parsed; payload artifacts stay unread, so this never claims
/// full validation.
fn read_metadata(db : String) -> @dataset.DatasetView raise CliError {
  // Read and decode the manifest first.
  let manifest_text = read_optional(db + "/manifest.json")
  let manifest = @dataset.parse_json(manifest_text) catch {
    e => raise Invalid("\{db}/manifest.json: \{e}")
  }
  // Decode the manifest into its artifact references.
  let problems : Array[String] = []
  let stored = match @dataset.stored_manifest(manifest, problems) {
    Some(stored) => stored
    None => raise Invalid("invalid dataset " + db + ": " + problems.join("; "))
  }
  if problems.length() > 0 {
    raise Invalid("invalid dataset " + db + ": " + problems.join("; "))
  }
  // Build a path -> ArtifactRef index; a metadata path must be listed exactly
  // once.
  let refs_by_path : Map[String, @dataset.ArtifactRef] = Map([])
  for item in stored.refs {
    if refs_by_path.contains(item.path()) {
      raise Invalid("duplicate artifact reference " + item.path())
    }
    refs_by_path[item.path()] = item
  }
  // Read a required metadata file, verify its raw bytes and record count
  // against its reference, then hand the verified text to the caller.
  let verified_metadata = (name : String) => {
    let text = read_optional(db + "/" + name)
    let item = match refs_by_path.get(name) {
      Some(item) => item
      None =>
        raise Invalid("the dataset does not list the metadata artifact " + name)
    }
    let artifact_problems = @dataset.validate_artifact(item, text)
    if artifact_problems.length() > 0 {
      raise Invalid(
        "corrupt artifact " + name + ": " + artifact_problems.join("; "),
      )
    }
    text
  }
  let candidates_text = verified_metadata("candidates.jsonl")
  let candidates = @dataset.parse_jsonl(candidates_text) catch {
    e => raise Invalid("\{db}/candidates.jsonl: \{e}")
  }
  let entries_text = verified_metadata("entries.jsonl")
  let entries = @dataset.parse_jsonl(entries_text) catch {
    e => raise Invalid("\{db}/entries.jsonl: \{e}")
  }
  let diagnostics_text = verified_metadata("diagnostics.jsonl")
  let diagnostics = @dataset.parse_jsonl(diagnostics_text) catch {
    e => raise Invalid("\{db}/diagnostics.jsonl: \{e}")
  }
  let statistics_text = verified_metadata("statistics.json")
  let statistics = @dataset.parse_json(statistics_text) catch {
    e => raise Invalid("\{db}/statistics.json: \{e}")
  }
  let view = @dataset.DatasetView::new(
    manifest~,
    entries~,
    candidates~,
    diagnostics~,
    statistics~,
    evidence=Map([]),
    graphs=Map([]),
  )
  let errors = @dataset.validate_metadata(view)
  if errors.length() > 0 {
    raise Invalid("invalid dataset " + db + ": " + errors.join("; "))
  }
  view
}

///|
/// Every stored file of a dataset, by normalized relative path. Only the
/// full validator and an explicit artifact read use this.
fn read_all_files(db : String) -> Map[String, String] raise CliError {
  let files : Map[String, String] = Map([])
  for
    name in [
      "manifest.json", "inventory.jsonl", "entries.jsonl", "candidates.jsonl", "diagnostics.jsonl",
      "statistics.json",
    ] {
    let path = db + "/" + name
    if @fs.path_exists(path) {
      files[name] = @fs.read_file_to_string(path) catch {
        _ => raise Unreadable("cannot read " + path)
      }
    }
  }
  for pair in [("evidence", "evidence/"), ("graphs", "graphs/")] {
    let (dir, prefix) = pair
    for name, text in read_dir_map(db + "/" + dir, prefix) {
      files[name] = text
    }
  }
  files
}

///|
/// Reads a dataset and validates every artifact and cross-reference.
fn read_validated(
  db : String,
) -> (@dataset.DatasetView, Array[String]) raise CliError {
  let files = read_all_files(db)
  let manifest = @dataset.parse_json(files.get("manifest.json").unwrap_or("")) catch {
    e => raise Invalid("\{db}/manifest.json: \{e}")
  }
  let records = (name : String) => {
    @dataset.parse_jsonl(files.get(name).unwrap_or("")) catch {
      e => raise Invalid("\{db}/" + name + ": \{e}")
    }
  }
  let statistics = @dataset.parse_json(
    files.get("statistics.json").unwrap_or(""),
  ) catch {
    e => raise Invalid("\{db}/statistics.json: \{e}")
  }
  let evidence : Map[String, String] = Map([])
  let graphs : Map[String, String] = Map([])
  for path, text in files {
    if path.has_prefix("evidence/") {
      evidence[path] = text
    } else if path.has_prefix("graphs/") {
      graphs[path] = text
    }
  }
  let view = @dataset.DatasetView::new(
    manifest~,
    entries=records("entries.jsonl"),
    candidates=records("candidates.jsonl"),
    diagnostics=records("diagnostics.jsonl"),
    statistics~,
    evidence~,
    graphs~,
  )
  (view, @dataset.validate_full(view, files))
}

///|
/// `rille validate --db <dir>`: full validation, nonzero on any error.
fn run_validate(db : String) -> String raise CliError {
  let (_, errors) = read_validated(db)
  let report : Map[String, Json] = Map([])
  report["schema"] = Json::string("rille.validate/1")
  report["db"] = Json::string(db)
  report["scope"] = Json::string("full")
  report["ok"] = Json::boolean(errors.length() == 0)
  report["errors"] = Json::array(errors.map(Json::string))
  if errors.length() > 0 {
    raise Invalid("dataset " + db + " failed validation: " + errors.join("; "))
  }
  Json::object(report).stringify() + "\n"
}

///|
fn run_findings(
  db : String,
  rule : String?,
  package_path : String?,
  file : String?,
  limit : Int32,
  cursor : String?,
  max_output_bytes : Int32?,
) -> String raise CliError {
  let view = read_metadata(db)
  let filter = @dataset.FindingFilter::new(rule~, package_path~, file~)
  let document = view.findings(filter~, limit~, cursor~, max_output_bytes~) catch {
    @dataset.DatasetError::StaleCursor(message~) => raise Usage(message)
    @dataset.DatasetError::InvalidCursor(message~) => raise Usage(message)
    e => raise Invalid("\{e}")
  }
  document.stringify() + "\n"
}

///|
fn run_inspect(
  db : String,
  id : String,
  view_name : String,
  max_nodes : Int32,
  max_output_bytes : Int32?,
) -> String raise CliError {
  let metadata = read_metadata(db)
  let plan = metadata.inspect_plan(id~, view=view_name) catch {
    @dataset.DatasetError::NotFound(id~) => raise Entry("no candidate \{id}")
    e => raise Invalid("\{e}")
  }
  // Only the planned artifacts are read, and each is checked against its
  // reference before it is used.
  let problems : Array[String] = []
  let stored = match @dataset.stored_manifest(metadata.manifest(), problems) {
    Some(stored) => stored
    None => raise Invalid("invalid dataset " + db + ": " + problems.join("; "))
  }
  if problems.length() > 0 {
    raise Invalid("invalid dataset " + db + ": " + problems.join("; "))
  }
  let evidence : Map[String, String] = Map([])
  let graphs : Map[String, String] = Map([])
  for path in plan {
    let mut found : @dataset.ArtifactRef? = None
    for item in stored.refs {
      if item.path == path {
        found = Some(item)
      }
    }
    let item = match found {
      Some(item) => item
      None => raise Invalid("the dataset does not list the artifact " + path)
    }
    let text = @fs.read_file_to_string(db + "/" + path) catch {
      _ => raise Unreadable("cannot read " + db + "/" + path)
    }
    let artifact_problems = @dataset.validate_artifact(item, text)
    if artifact_problems.length() > 0 {
      raise Invalid(
        "corrupt artifact " + path + ": " + artifact_problems.join("; "),
      )
    }
    if path.has_prefix("evidence/") {
      evidence[path] = text
    } else {
      graphs[path] = text
    }
  }
  let view = @dataset.DatasetView::new(
    manifest=metadata.manifest(),
    entries=metadata.entries(),
    candidates=metadata.candidates(),
    diagnostics=metadata.diagnostics(),
    statistics=metadata.statistics(),
    evidence~,
    graphs~,
  )
  let document = view.inspect(
    id~,
    view=view_name,
    max_nodes~,
    max_output_bytes~,
  ) catch {
    @dataset.DatasetError::NotFound(id~) => raise Entry("no candidate \{id}")
    e => raise Invalid("\{e}")
  }
  document.stringify() + "\n"
}

///|
/// The document printed when a scan writes a dataset.
fn dataset_summary(out : String, dataset : @dataset.Dataset) -> String {
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.scan/1")
  m["out"] = Json::string(out)
  m["manifest"] = dataset.manifest_json(dataset.artifact_refs())
  Json::object(m).stringify(indent=2) + "\n"
}
