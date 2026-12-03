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
/// Reads a stored dataset. A missing optional record file is an empty
/// record set only where the writer may legitimately omit it.
fn read_dataset(
  db : String,
  full~ : Bool,
) -> @dataset.DatasetView raise CliError {
  let manifest_text = read_optional(db + "/manifest.json")
  let manifest = @dataset.parse_json(manifest_text) catch {
    e => raise Invalid("\{db}/manifest.json: \{e}")
  }
  let candidates = @dataset.parse_jsonl(read_optional(db + "/candidates.jsonl")) catch {
    e => raise Invalid("\{db}/candidates.jsonl: \{e}")
  }
  let entries = if full {
    @dataset.parse_jsonl(read_optional(db + "/entries.jsonl")) catch {
      e => raise Invalid("\{db}/entries.jsonl: \{e}")
    }
  } else {
    []
  }
  let diagnostics = if full {
    @dataset.parse_jsonl(read_optional(db + "/diagnostics.jsonl")) catch {
      e => raise Invalid("\{db}/diagnostics.jsonl: \{e}")
    }
  } else {
    []
  }
  let statistics = if full {
    @dataset.parse_json(read_optional(db + "/statistics.json")) catch {
      e => raise Invalid("\{db}/statistics.json: \{e}")
    }
  } else {
    Json::null()
  }
  let evidence = if full {
    read_dir_map(db + "/evidence", "evidence/")
  } else {
    Map([])
  }
  let graphs = if full {
    read_dir_map(db + "/graphs", "graphs/")
  } else {
    Map([])
  }
  let view = @dataset.DatasetView::new(
    manifest~,
    entries~,
    candidates~,
    diagnostics~,
    statistics~,
    evidence~,
    graphs~,
  )
  let errors = view.validate(full~)
  if errors.length() > 0 {
    raise Invalid("invalid dataset " + db + ": " + errors.join("; "))
  }
  view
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
  let view = read_dataset(db, full=false)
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
  let view = read_dataset(db, full=true)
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
  m["manifest"] = dataset.manifest_json()
  Json::object(m).stringify(indent=2) + "\n"
}
