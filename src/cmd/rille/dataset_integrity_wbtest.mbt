// Metadata integrity: `findings` and `inspect` verify every metadata file
// against its manifest artifact reference before parsing it. A modified
// judgment, summary, entry or statistic is rejected even when the record count
// is unchanged, and a missing artifact reference is rejected. Unrelated graph
// payloads stay unread.

///|
fn integrity_status(args : Array[String]) -> (Int32, String) {
  try run(args[:]) catch {
    e => (e.exit_status(), e.message())
  } noraise {
    output => (0, output)
  }
}

///|
fn integrity_remove_tree(path : String) -> Unit {
  if !@fs.path_exists(path) {
    return
  }
  let is_dir = @fs.is_dir(path) catch { _ => return }
  if is_dir {
    let entries = @fs.read_dir(path) catch { _ => return }
    for name in entries {
      integrity_remove_tree(path + "/" + name)
    }
    @fs.remove_dir(path) catch {
      _ => ()
    }
  } else {
    @fs.remove_file(path) catch {
      _ => ()
    }
  }
}

///|
/// Writes a fresh evidence dataset for the `semantics` package and returns its
/// directory.
fn integrity_dataset(name : String) -> String raise {
  let dir = "_build/metadata-integrity/" + name
  integrity_remove_tree(dir)
  let scan_args : Array[String] = [
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "evidence", "--out", dir,
  ]
  ignore(run(scan_args[:]))
  dir
}

///|
/// Rewrites the first record of a JSONL file after applying `mutate`.
fn integrity_mutate_first_jsonl(
  dir : String,
  file : String,
  mutate : (Map[String, Json]) -> Unit,
) -> Unit raise {
  let path = dir + "/" + file
  let text = @fs.read_file_to_string(path)
  let out = StringBuilder()
  let mut done = false
  for line in text.split("\n") {
    if line.trim() == "" {
      continue
    }
    let record = @dataset.parse_json(line.to_owned()) catch {
      e => fail("cannot parse \{file}: \{e}")
    }
    let map = match record {
      Json::Object(map) => map
      _ => fail("a record of \{file} is not an object")
    }
    if !done {
      mutate(map)
      done = true
    }
    out.write_string(Json::object(map).stringify())
    out.write_char('\n')
  }
  @fs.write_string_to_file(path, out.to_string())
}

///|
fn integrity_json_object(json : Json) -> Map[String, Json] {
  match json {
    Json::Object(map) => map
    _ => Map([])
  }
}

///|
fn integrity_assert_rejected(
  args : Array[String],
  needle : String,
) -> Unit raise {
  let (status, message) = integrity_status(args)
  if status != 4 || !message.contains(needle) {
    fail("expected exit 4 with `\{needle}`, got exit \{status}: \{message}")
  }
}

///|
// oracle: T1
test "a modified candidate judgment with unchanged record count is rejected" {
  let dir = integrity_dataset("judgment")
  integrity_mutate_first_jsonl(dir, "candidates.jsonl", map => {
    let status = integrity_json_object(
      map.get("obligation_status").unwrap_or(Json::null()),
    )
    let copy : Map[String, Json] = Map([])
    for key, value in status {
      copy[key] = value
    }
    copy["judgment"] = Json::string("proven")
    map["obligation_status"] = Json::object(copy)
  })
  integrity_assert_rejected(["findings", "--db", dir], "corrupt artifact")
  // inspect also reads metadata first, so it rejects before any id lookup.
  integrity_assert_rejected(
    ["inspect", "--db", dir, "--id", "cand-absent", "--view", "summary"],
    "corrupt artifact",
  )
}

///|
// oracle: T1
test "a modified candidate summary is rejected" {
  let dir = integrity_dataset("summary")
  integrity_mutate_first_jsonl(dir, "candidates.jsonl", map => {
    map["summary"] = Json::string("tampered summary")
  })
  integrity_assert_rejected(["findings", "--db", dir], "corrupt artifact")
}

///|
// oracle: T1
test "modified entry metadata is rejected" {
  let dir = integrity_dataset("entry")
  integrity_mutate_first_jsonl(dir, "entries.jsonl", map => {
    let entry = integrity_json_object(map.get("entry").unwrap_or(Json::null()))
    entry["display"] = Json::string("tampered")
    map["entry"] = Json::object(entry)
  })
  integrity_assert_rejected(["findings", "--db", dir], "corrupt artifact")
}

///|
// oracle: T1
test "modified statistics are rejected" {
  let dir = integrity_dataset("statistics")
  let path = dir + "/statistics.json"
  let text = @fs.read_file_to_string(path)
  let statistics = @dataset.parse_json(text) catch {
    e => fail("cannot parse statistics.json: \{e}")
  }
  let map = integrity_json_object(statistics)
  let copy : Map[String, Json] = Map([])
  for key, value in map {
    copy[key] = value
  }
  match copy.get("entries_total") {
    Some(Json::Number(value, ..)) =>
      copy["entries_total"] = Json::number(value + 1.0)
    _ => copy["entries_total"] = Json::number(99.0)
  }
  @fs.write_string_to_file(path, Json::object(copy).stringify(indent=2) + "\n")
  integrity_assert_rejected(["findings", "--db", dir], "corrupt artifact")
}

///|
// oracle: T1
test "a missing metadata artifact reference is rejected" {
  let dir = integrity_dataset("missing-ref")
  let path = dir + "/manifest.json"
  let text = @fs.read_file_to_string(path)
  let manifest = @dataset.parse_json(text) catch {
    e => fail("cannot parse manifest.json: \{e}")
  }
  let map = integrity_json_object(manifest)
  let artifacts = match map.get("artifacts") {
    Some(Json::Array(values)) => values
    _ => []
  }
  let filtered = artifacts.filter(item => {
    match item {
      Json::Object(fields) =>
        fields.get("path") != Some(Json::string("candidates.jsonl"))
      _ => true
    }
  })
  let copy : Map[String, Json] = Map([])
  for key, value in map {
    copy[key] = value
  }
  copy["artifacts"] = Json::array(filtered)
  @fs.write_string_to_file(path, Json::object(copy).stringify(indent=2) + "\n")
  integrity_assert_rejected(
    ["findings", "--db", dir],
    "does not list the metadata artifact",
  )
}

///|
// oracle: T1
test "valid metadata queries work when graph artifacts are unavailable" {
  let dir = integrity_dataset("valid-no-graphs")
  integrity_remove_tree(dir + "/graphs")
  let (status, _) = integrity_status(["findings", "--db", dir, "--limit", "3"])
  assert_eq(status, 0)
}
