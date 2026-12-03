// R2-3: discovery failures are recorded instead of disappearing, the coverage
// claim is computed against the recorded selection, and every non-complete
// entry is reachable through a bounded, exact page.

///|
let cw_root = "testdata/acceptance/repo"

///|
/// The disk adapter, except that the calls named by `fail_list`,
/// `fail_classify` and `fail_read` (path suffixes) fail.
fn cw_io(
  fail_list~ : String? = None,
  fail_classify~ : String? = None,
  fail_read~ : String? = None,
  replace_read~ : (String, String)? = None,
) -> DiscoveryIo {
  let disk = disk_discovery_io()
  let hits = (rule : String?, path : String) => {
    match rule {
      Some(suffix) => path.has_suffix(suffix)
      None => false
    }
  }
  {
    list: dir => {
      if hits(fail_list, dir) {
        Err("Permission denied")
      } else {
        (disk.list)(dir)
      }
    },
    is_dir: path => {
      if hits(fail_classify, path) {
        Err("Input/output error")
      } else {
        (disk.is_dir)(path)
      }
    },
    read: path => {
      match replace_read {
        Some((suffix, text)) if path.has_suffix(suffix) =>
          return (Some(text), None)
        _ => ()
      }
      if hits(fail_read, path) {
        (None, Some("Permission denied"))
      } else {
        (disk.read)(path)
      }
    },
  }
}

///|
fn cw_summary(repository : @inventory.Repository) -> Json raise {
  let result = @scan.scan(
    repository,
    @inventory.Selection::none(),
    profile=@scan.Profile::Evidence,
    findings=@scan.FindingScope::Selected,
    depth=1,
    producer=producer(cw_root),
  )
  @dataset.Dataset::build(result).coverage_summary()
}

///|
fn cw_text(json : Json, key : String) -> String {
  match json {
    Json::Object(map) =>
      match map.get(key) {
        Some(Json::String(text)) => text
        Some(other) => other.stringify()
        None => ""
      }
    _ => ""
  }
}

///|
// oracle: A
test "discovery: an unlisted directory is a recorded failure, not an empty package" {
  let normal = repository_from_disk(cw_root, "native")
  assert_true(normal.inputs().discovery_complete())
  let repository = repository_from_disk(
    cw_root,
    "native",
    io=cw_io(fail_list=Some("/src/alpha")),
  )
  let inputs = repository.inputs()
  assert_true(!inputs.discovery_complete())
  let failures = inputs.discovery_failures()
  assert_eq(failures.length(), 1)
  assert_eq(failures[0].path(), "src/alpha")
  assert_eq(failures[0].code(), "list_directory_failed")
  assert_true(failures[0].message().contains("Permission denied"))
  // No package is invented for the directory, and the snapshot identity
  // differs from the complete discovery.
  let inventory = @inventory.Inventory::build(repository)
  assert_true(!inventory.package_list().iter().any(p => p.path() == "alpha"))
  assert_true(inputs.id() != normal.inputs().id())
  assert_true(
    inputs.diagnostics().iter().any(d => d.contains("list_directory_failed")),
  )
  // The scan of what was found still runs, and its claim says so.
  let summary = cw_summary(repository)
  assert_eq(cw_text(summary, "complete_claim"), "discovery_incomplete")
  assert_eq(cw_text(summary, "discovery_complete"), "false")
  assert_true(
    summary.stringify().contains("\"discovery_failures\":{\"count\":1"),
  )
}

///|
// oracle: A
test "discovery: an entry that cannot be classified is recorded, and the root fails" {
  let repository = repository_from_disk(
    cw_root,
    "native",
    io=cw_io(fail_classify=Some("/src/beta")),
  )
  let failures = repository.inputs().discovery_failures()
  assert_eq(failures.length(), 1)
  assert_eq(failures[0].path(), "src/beta")
  assert_eq(failures[0].code(), "classify_entry_failed")
  assert_true(!repository.inputs().discovery_complete())
  // The source root itself cannot be listed: an explicit error, no dataset.
  let root_error = try {
    ignore(
      repository_from_disk(cw_root, "native", io=cw_io(fail_list=Some("/src"))),
    )
    ""
  } catch {
    Unreadable(message) => message
    e => e.message()
  }
  assert_true(root_error.contains("cannot read the directory"))
  // An unreadable moon.mod is the existing explicit error.
  let module_error = try {
    ignore(
      repository_from_disk(
        cw_root,
        "native",
        io=cw_io(fail_read=Some("/moon.mod")),
      ),
    )
    ""
  } catch {
    Unreadable(message) => message
    e => e.message()
  }
  assert_true(module_error.contains("moon.mod"))
}

///|
// oracle: A
test "discovery: an unreadable source file or package config leaves a declaration gap" {
  let repository = repository_from_disk(
    cw_root,
    "native",
    io=cw_io(fail_read=Some("/src/alpha/alpha.mbt")),
  )
  // Directory discovery was complete; the file is a failed source input.
  assert_true(repository.inputs().discovery_complete())
  let input = repository
    .inputs()
    .inputs()
    .filter(i => i.relative_path() == "src/alpha/alpha.mbt")
  assert_eq(input.length(), 1)
  assert_eq(input[0].state(), @inventory.InputState::Unreadable)
  let summary = cw_summary(repository)
  assert_eq(cw_text(summary, "complete_claim"), "discovery_incomplete")
  assert_true(summary.stringify().contains("\"kind\":\"unreadable\""))
  // An unreadable package config is a gap of its own.
  let config = repository_from_disk(
    cw_root,
    "native",
    io=cw_io(fail_read=Some("/src/beta/moon.pkg")),
  )
  let config_summary = cw_summary(config)
  assert_true(
    config_summary
    .stringify()
    .contains("\"kind\":\"package_config_unreadable\""),
  )
  assert_eq(cw_text(config_summary, "complete_claim"), "discovery_incomplete")
  // A config that does not parse is recorded as invalid, and is a gap too.
  let invalid = repository_from_disk(
    cw_root,
    "native",
    io=cw_io(replace_read=Some(("/src/beta/moon.pkg", "import {{{"))),
  )
  let invalid_summary = cw_summary(invalid)
  assert_true(
    invalid_summary.stringify().contains("\"kind\":\"package_config_invalid\""),
  )
  // A directory without moon.pkg is a documented exclusion, not a gap: the
  // fixture's `nopkg` never appears among the gaps.
  let normal = cw_summary(repository_from_disk(cw_root, "native"))
  assert_true(!normal.stringify().contains("missing_package"))
  assert_true(normal.stringify().contains("\"kind\":\"parser\""))
}

///|
// oracle: A
test "discovery: failures round-trip through the stored manifest and are checked" {
  let inputs = repository_from_disk(
    cw_root,
    "native",
    io=cw_io(fail_list=Some("/src/alpha")),
  ).inputs()
  let json = inputs.to_json()
  let back = @inventory.SourceInputManifest::from_json(json)
  assert_eq(back.id(), inputs.id())
  assert_eq(back.discovery_failures(), inputs.discovery_failures())
  let edit = (key : String, value : Json) => {
    match json {
      Json::Object(map) => {
        let copy : Map[String, Json] = Map([])
        for k, v in map {
          copy[k] = v
        }
        copy[key] = value
        Json::object(copy)
      }
      other => other
    }
  }
  let refused = (candidate : Json) => {
    try {
      ignore(@inventory.SourceInputManifest::from_json(candidate))
      false
    } catch {
      _ => true
    }
  }
  // A complete discovery with failures, an empty failure list, an unknown
  // code and an extra field are all refused.
  assert_true(refused(edit("discovery_complete", Json::boolean(true))))
  assert_true(refused(edit("discovery_failures", Json::array([]))))
  let failure = (fields : Array[(String, String)]) => {
    Json::array([Json::object(Map(fields.map(p => (p.0, Json::string(p.1)))))])
  }
  assert_true(
    refused(
      edit(
        "discovery_failures",
        failure([("path", "src/x"), ("code", "guessed"), ("message", "m")]),
      ),
    ),
  )
  assert_true(
    refused(
      edit(
        "discovery_failures",
        failure([
          ("path", "src/x"),
          ("code", "list_directory_failed"),
          ("message", "m"),
          ("extra", "e"),
        ]),
      ),
    ),
  )
}

///|
/// A module with 25 free functions and one parse error in the same file: 26
/// partial entries, more than one summary's worth of examples.
fn cw_many_module() -> String raise {
  let root = "_build/coverage-many/module"
  integrity_remove_tree("_build/coverage-many")
  @fs.create_dir("_build/coverage-many")
  @fs.create_dir(root)
  @fs.create_dir(root + "/src")
  @fs.create_dir(root + "/src/many")
  @fs.write_string_to_file(
    root + "/moon.mod",
    "name = \"Test/many\"\nversion = \"0.1.0\"\nsource = \"src\"\n",
  )
  @fs.write_string_to_file(root + "/src/moon.pkg", "")
  @fs.write_string_to_file(root + "/src/many/moon.pkg", "")
  let text = StringBuilder()
  for i in 0..<25 {
    text.write_string(
      "pub fn f\{i}(x : Int) -> Int { if x > \{i} { x } else { 0 } }\n",
    )
  }
  text.write_string("pub fn broken( {\n  1\n}\n")
  @fs.write_string_to_file(root + "/src/many/many.mbt", text.to_string())
  root
}

///|
// oracle: A
test "coverage: more than 20 non-complete entries are all reachable by page" {
  let root = cw_many_module()
  let db = "_build/coverage-many/db"
  let (status, summary) = acceptance_status([
    "scan", "--module", root, "--profile", "evidence", "--out", db, "--format", "summary",
  ])
  assert_eq(status, 0)
  assert_true(summary.contains("\"selected\":26"))
  assert_true(summary.contains("\"partial\":26"))
  assert_true(summary.contains("\"failures_omitted\":6"))
  // The parse error leaves the file's declarations unknown.
  assert_true(summary.contains("\"complete_claim\":\"discovery_incomplete\""))
  // Page 1 and page 2 together return every partial entry exactly once.
  let (first_status, first) = acceptance_status([
    "coverage", "--db", db, "--status", "partial", "--limit", "20",
  ])
  assert_eq(first_status, 0)
  let first_json = @dataset.parse_json(first)
  assert_eq(cw_text(first_json, "returned"), "20")
  assert_eq(cw_text(first_json, "truncated"), "true")
  let cursor = cw_text(first_json, "next_cursor")
  let (second_status, second) = acceptance_status([
    "coverage", "--db", db, "--status", "partial", "--limit", "20", "--cursor", cursor,
  ])
  assert_eq(second_status, 0)
  let second_json = @dataset.parse_json(second)
  assert_eq(cw_text(second_json, "returned"), "6")
  assert_eq(cw_text(second_json, "truncated"), "false")
  let ids : Map[String, Unit] = Map([])
  for page in [first_json, second_json] {
    match page {
      Json::Object(map) =>
        match map.get("entries") {
          Some(Json::Array(entries)) =>
            for entry in entries {
              let id = cw_text(entry, "entry_id")
              assert_true(!ids.contains(id))
              ids[id] = ()
              assert_true(
                cw_text(entry, "selector").has_prefix("rille.declaration/1:"),
              )
              assert_true(cw_text(entry, "stages").contains("structural"))
            }
          _ => fail("no entries")
        }
      _ => fail("not an object")
    }
  }
  assert_eq(ids.length(), 26)
  // The cursor is bound to the filter and the dataset.
  let (other, other_message) = acceptance_status([
    "coverage", "--db", db, "--status", "failed", "--cursor", cursor,
  ])
  assert_eq(other, 2)
  assert_true(other_message.contains("--status"))
  let (foreign, _) = acceptance_status([
    "coverage", "--db", db, "--cursor", "cov1:dataset-other:*:1",
  ])
  assert_eq(foreign, 2)
  // An unknown status is a usage error; an empty filter means all.
  let (unknown, unknown_message) = acceptance_status([
    "coverage", "--db", db, "--status", "done",
  ])
  assert_eq(unknown, 2)
  assert_true(unknown_message.contains("expected complete"))
  let (all_status, all_page) = acceptance_status([
    "coverage", "--db", db, "--limit", "100",
  ])
  assert_eq(all_status, 0)
  assert_true(all_page.contains("\"status\":\"all\""))
  assert_true(all_page.contains("\"returned\":26"))
  // A budget that cannot hold one entry is refused, never an empty page that
  // would leave the cursor in place.
  let (_, one) = acceptance_status([
    "coverage", "--db", db, "--status", "partial", "--limit", "1",
  ])
  let one_size = compact_cli_bytes(one)
  let (exact, exact_page) = acceptance_status([
    "coverage",
    "--db",
    db,
    "--status",
    "partial",
    "--limit",
    "1",
    "--max-output-bytes",
    one_size.to_string(),
  ])
  assert_eq(exact, 0)
  assert_eq(exact_page, one)
  let (tight, tight_message) = acceptance_status([
    "coverage",
    "--db",
    db,
    "--status",
    "partial",
    "--max-output-bytes",
    (one_size - 1).to_string(),
  ])
  assert_eq(tight, 2)
  assert_true(tight_message.contains("does not fit"))
}

///|
// oracle: A
test "coverage: a failed entry is rerun from its printed selector in a fresh dataset" {
  let db = "_build/coverage-rerun/db"
  let fresh = "_build/coverage-rerun/fresh"
  integrity_remove_tree("_build/coverage-rerun")
  ignore(
    run(
      [
        "scan", "--module", cw_root, "--profile", "evidence", "--out", db, "--format",
        "summary",
      ][:],
    ),
  )
  let (_, page) = acceptance_status([
    "coverage", "--db", db, "--status", "partial",
  ])
  let entry = match @dataset.parse_json(page) {
    Json::Object(map) =>
      match map.get("entries") {
        Some(Json::Array([entry, ..])) => entry
        _ => fail("no partial entry")
      }
    _ => fail("not an object")
  }
  let selector = cw_text(entry, "selector")
  // The inventory prints the same token for the same declaration.
  let (_, inventory) = acceptance_status(["inventory", "--module", cw_root])
  assert_true(inventory.contains(selector))
  let (status, rerun) = acceptance_status([
    "scan", "--module", cw_root, "--declaration-id", selector, "--profile", "evidence",
    "--out", fresh, "--format", "summary",
  ])
  assert_eq(status, 0)
  assert_true(rerun.contains("\"selected\":1"))
  assert_true(rerun.contains(cw_text(entry, "entry_id")))
  // Another target or snapshot selects nothing and writes nothing.
  let other = "_build/coverage-rerun/other"
  let (target_status, target_message) = acceptance_status([
    "scan", "--module", cw_root, "--declaration-id", selector, "--target", "js",
    "--out", other, "--format", "summary",
  ])
  assert_eq(target_status, 2)
  assert_true(target_message.contains("for target `native`"))
  let stale = selector.replace(old="snapshot-", new="snapshot-0")
  let (stale_status, _) = acceptance_status([
    "scan", "--module", cw_root, "--declaration-id", stale, "--out", other, "--format",
    "summary",
  ])
  assert_eq(stale_status, 2)
  assert_true(!@fs.path_exists(other))
}

///|
// oracle: A
test "coverage: a dataset without a recorded selection or stages claims nothing" {
  let db = "_build/coverage-rerun-old/db"
  integrity_remove_tree("_build/coverage-rerun-old")
  ignore(
    run(
      [
        "scan", "--module", cw_root, "--entry", "stable_condition", "--profile",
        "evidence", "--out", db, "--format", "summary",
      ][:],
    ),
  )
  let view = read_metadata(db)
  let strip = (json : Json, key : String) => {
    match json {
      Json::Object(map) => {
        let copy : Map[String, Json] = Map([])
        for k, v in map {
          if k != key {
            copy[k] = v
          }
        }
        Json::object(copy)
      }
      other => other
    }
  }
  let manifest = match view.manifest() {
    Json::Object(map) => {
      let copy : Map[String, Json] = Map([])
      for k, v in map {
        copy[k] = v
      }
      copy["analysis_configuration"] = strip(
        map.get("analysis_configuration").unwrap_or(Json::null()),
        "declarations",
      )
      copy["source_inputs"] = strip(
        map.get("source_inputs").unwrap_or(Json::null()),
        "discovery_complete",
      )
      Json::object(copy)
    }
    other => other
  }
  let old = @dataset.DatasetView::new(
    manifest~,
    entries=view.entries().map(e => strip(e, "stages")),
    candidates=view.candidates(),
    diagnostics=view.diagnostics(),
    statistics=view.statistics(),
    evidence=Map([]),
    graphs=Map([]),
  )
  let page = old
    .coverage_page(status=None, limit=5, cursor=None, max_output_bytes=None)
    .stringify()
  assert_true(page.contains("\"selected\":\"not_available\""))
  assert_true(page.contains("\"discovery_complete\":\"not_available\""))
  assert_true(page.contains("\"complete_claim\":\"unknown\""))
  assert_true(page.contains("\"stages\":\"not_available\""))
}
