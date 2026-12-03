// Release smoke: the documented commands run end to end — inventory, scoped
// scan, persistent evidence dataset, validation, findings, cursor pagination
// and every inspect view — plus the three policy files grant the documented
// read/write permissions.

///|
fn smoke_status(args : Array[String]) -> (Int32, String) {
  try run(args[:]) catch {
    e => (e.exit_status(), e.message())
  } noraise {
    output => (0, output)
  }
}

///|
fn smoke_remove_tree(path : String) -> Unit {
  if !@fs.path_exists(path) {
    return
  }
  let is_dir = @fs.is_dir(path) catch { _ => return }
  if is_dir {
    let entries = @fs.read_dir(path) catch { _ => return }
    for name in entries {
      smoke_remove_tree(path + "/" + name)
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
fn smoke_object(json : Json) -> Map[String, Json] {
  match json {
    Json::Object(map) => map
    _ => Map([])
  }
}

///|
fn smoke_text(json : Json, key : String) -> String {
  match json {
    Json::Object(map) =>
      match map.get(key) {
        Some(Json::String(value)) => value
        _ => ""
      }
    _ => ""
  }
}

///|
fn smoke_array(json : Json, key : String) -> Array[Json] {
  match json {
    Json::Object(map) =>
      match map.get(key) {
        Some(Json::Array(values)) => values
        _ => []
      }
    _ => []
  }
}

///|
fn smoke_dataset_dir() -> String raise {
  let dir = "_build/smoke/analysis"
  smoke_remove_tree(dir)
  let (status, _) = smoke_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "evidence", "--out", dir,
  ])
  assert_eq(status, 0)
  dir
}

///|
// oracle: T5
test "release smoke: inventory, scan, dataset, validate, findings and inspect" {
  // inventory
  let (inv_status, inv_out) = smoke_status([
    "inventory", "--module", "testdata/acceptance/repo",
  ])
  assert_eq(inv_status, 0)
  assert_true(inv_out.contains("\"schema\": \"rille.inventory/1\""))

  // scoped structural scan, stdout only
  let (scan_status, scan_out) = smoke_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "structural",
  ])
  assert_eq(scan_status, 0)
  assert_true(scan_out.contains("\"schema\": \"rille.scan/1\""))

  // persistence
  let dir = smoke_dataset_dir()

  // validation
  let (val_status, val_out) = smoke_status(["validate", "--db", dir])
  assert_eq(val_status, 0)
  assert_true(val_out.contains("\"ok\":true"))

  // findings
  let (find_status, find_out) = smoke_status([
    "findings", "--db", dir, "--limit", "2",
  ])
  assert_eq(find_status, 0)
  assert_true(find_out.contains("\"schema\":\"rille.findings/1\""))
  let page = @dataset.parse_json(find_out) catch {
    e => fail("findings output: \{e}")
  }
  let candidates = smoke_array(page, "candidates")
  assert_true(candidates.length() >= 1)
  let first_id = smoke_text(candidates[0], "id")
  assert_true(first_id != "")

  // cursor pagination: --limit 1 then follow next_cursor
  let (p1_status, p1_out) = smoke_status([
    "findings", "--db", dir, "--limit", "1",
  ])
  assert_eq(p1_status, 0)
  let p1 = @dataset.parse_json(p1_out) catch { e => fail("page 1: \{e}") }
  let cursor = smoke_text(p1, "next_cursor")
  assert_true(cursor != "")
  let (p2_status, p2_out) = smoke_status([
    "findings", "--db", dir, "--limit", "1", "--cursor", cursor,
  ])
  assert_eq(p2_status, 0)
  let p2 = @dataset.parse_json(p2_out) catch { e => fail("page 2: \{e}") }
  let p2_candidates = smoke_array(p2, "candidates")
  let second_id = if p2_candidates.length() >= 1 {
    smoke_text(p2_candidates[0], "id")
  } else {
    ""
  }
  assert_true(second_id != first_id)

  // every inspect view
  for view in ["summary", "evidence", "graph"] {
    let (status, out) = smoke_status([
      "inspect", "--db", dir, "--id", first_id, "--view", view,
    ])
    assert_eq(status, 0)
    assert_true(out.contains("\"schema\":\"rille.inspect/1\""))
  }
}

///|
// oracle: T5
test "the policy files grant the documented permissions" {
  for
    policy in [
      "skill/policy.readonly.example.json", "skill/policy.query.example.json", "skill/policy.artifact.example.json",
    ] {
    let text = @fs.read_file_to_string(policy) catch {
      _ => fail("cannot read \{policy}")
    }
    let json = @dataset.parse_json(text) catch { e => fail("\{policy}: \{e}") }
    let fs_map = smoke_object(json)
    let fs = match fs_map.get("fs") {
      Some(Json::Object(fs)) => fs
      _ => fail("\{policy}: missing fs object")
    }
    match fs.get("read") {
      Some(Json::Array(_)) => ()
      _ => fail("\{policy}: missing fs.read array")
    }
  }
  // The query policy grants no write access.
  let query_text = @fs.read_file_to_string("skill/policy.query.example.json") catch {
    _ => fail("cannot read query policy")
  }
  let query = @dataset.parse_json(query_text) catch {
    _ => fail("query policy")
  }
  let query_fs = match smoke_object(query).get("fs") {
    Some(Json::Object(fs)) => fs
    _ => fail("query policy: missing fs object")
  }
  match query_fs.get("write") {
    None => ()
    Some(Json::Array(values)) if values.length() == 0 => ()
    _ => fail("the query policy must not grant write access")
  }
  // The artifact policy grants write access.
  let artifact_text = @fs.read_file_to_string(
    "skill/policy.artifact.example.json",
  ) catch {
    _ => fail("cannot read artifact policy")
  }
  let artifact = @dataset.parse_json(artifact_text) catch {
    _ => fail("artifact policy")
  }
  let artifact_fs = match smoke_object(artifact).get("fs") {
    Some(Json::Object(fs)) => fs
    _ => fail("artifact policy: missing fs object")
  }
  match artifact_fs.get("write") {
    Some(Json::Array(values)) => assert_true(values.length() > 0)
    _ => fail("the artifact policy must grant write access")
  }
}
