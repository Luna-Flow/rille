// Coverage pages on a module with more than a thousand packages: an entry page
// carries a bounded summary, so its size does not grow with the number of
// packages, and the per-package, per-reason, per-kind and per-status counts
// are paged separately.

///|
let cb_packages : Int32 = 1030

///|
let cb_built : Ref[Bool] = { val: false, }

///|
let cb_db : String = "_build/coverage-bound/db"

///|
/// The package directory of package `i`; every tenth name is non-ASCII.
fn cb_package(i : Int32) -> String {
  let digits = (10000 + i).to_string()
  if i % 10 == 0 {
    "paquete_ü包_" + digits
  } else {
    "p_" + digits
  }
}

///|
/// Builds the module and its evidence dataset once per test process. Package
/// 7 holds a parse error, so discovery is incomplete for a real reason.
fn cb_setup() -> String raise {
  if cb_built.val {
    return cb_db
  }
  let root = "_build/coverage-bound/module"
  test_remove_tree("_build/coverage-bound")
  @fs.create_dir("_build/coverage-bound")
  @fs.create_dir(root)
  @fs.create_dir(root + "/src")
  @fs.write_string_to_file(
    root + "/moon.mod",
    "name = \"Test/wide\"\nversion = \"0.1.0\"\nsource = \"src\"\n",
  )
  @fs.write_string_to_file(root + "/src/moon.pkg", "")
  for i in 0..<cb_packages {
    let dir = root + "/src/" + cb_package(i)
    @fs.create_dir(dir)
    @fs.write_string_to_file(dir + "/moon.pkg", "")
    let body = if i == 7 {
      "pub fn broken( {\n  1\n}\n"
    } else {
      "pub fn f(x : Int) -> Int { if x > \{i} { x } else { 0 } }\n"
    }
    @fs.write_string_to_file(dir + "/f.mbt", body)
  }
  let (status, message) = acceptance_status([
    "scan", "--module", root, "--profile", "structural", "--out", cb_db, "--format",
    "summary",
  ])
  if status != 0 {
    fail("cannot scan the wide module: " + message)
  }
  cb_built.val = true
  cb_db
}

///|
fn cb_json(args : Array[String]) -> (Int32, String, Json?) {
  let (status, text) = acceptance_status(args)
  if status != 0 {
    return (status, text, None)
  }
  let json = @dataset.parse_json(text) catch {
    _ => return (status, text, None)
  }
  (status, text, Some(json))
}

///|
fn cb_number(json : Json, key : String) -> Int32 {
  match @frame.json_field(json, key) {
    Some(Json::Number(n, ..)) => n.to_int()
    _ => -1
  }
}

///|
/// The UTF-8 length of a response as `--max-output-bytes` counts it: the text
/// the command returns already ends with its newline.
fn cb_bytes(text : String) -> Int32 {
  @utf8.encode(text).length()
}

///|
/// Every page of one query, following `next_cursor`, with the items under
/// `key`; each page is at most `budget` bytes when one is given.
fn cb_traverse(
  args : Array[String],
  key : String,
  max_pages : Int32,
  budget? : Int32,
) -> Array[Json] raise {
  let items : Array[Json] = []
  let mut cursor : String? = None
  for _ in 0..<max_pages {
    let call = args.copy()
    match cursor {
      Some(value) => {
        call.push("--cursor")
        call.push(value)
      }
      None => ()
    }
    let (status, text, page) = cb_json(call)
    guard status == 0 && page is Some(page) else {
      fail("a page failed: " + text)
    }
    let returned = @frame.json_array_field(page, key)
    match budget {
      Some(budget) => assert_true(cb_bytes(text) <= budget, msg=text)
      None => ()
    }
    for item in returned {
      items.push(item)
    }
    match @frame.json_string_field(page, "next_cursor") {
      Some(next) => {
        // A cursor always progresses.
        assert_true(returned.length() > 0, msg=text)
        cursor = Some(next)
      }
      None => return items
    }
  }
  fail("the traversal did not end")
}

///|
test "coverage bound: an entry page fits a budget the full package map cannot" {
  let db = cb_setup()
  // The complete accounting, as `scan --format summary` prints it.
  let summary = read_metadata(db).coverage_summary()
  let full_map = @frame.json_field(summary, "by_package").unwrap()
  let (_, one_text, one) = cb_json(["coverage", "--db", db, "--limit", "1"])
  guard one is Some(one) else { fail(one_text) }
  // Half the size of the package map alone: no page under it could carry the
  // map, yet it holds the bounded envelope and many entries, so the traversal
  // stays short.
  let map_bytes = @utf8.encode(full_map.stringify()).length()
  let budget = map_bytes / 2
  assert_true(map_bytes > budget)
  assert_true(
    budget > cb_bytes(one_text) * 4,
    msg="the fixture is not wide enough",
  )
  let page_summary = @frame.json_field(one, "summary").unwrap()
  for key in ["by_package", "by_reason", "by_declaration_kind", "failures"] {
    assert_eq(@frame.json_field(page_summary, key), None)
  }
  // The meaning of coverage is unchanged.
  for
    key in [
      "selected", "records", "complete", "partial", "failed", "not_run", "invariant_ok",
      "records_match_selection", "discovery_complete", "complete_claim", "claim_reason",
    ] {
    assert_eq(
      @frame.json_field(page_summary, key),
      @frame.json_field(summary, key),
      msg=key,
    )
  }
  assert_eq(
    @frame.json_string_field(page_summary, "complete_claim"),
    Some("discovery_incomplete"),
  )
  assert_eq(cb_number(page_summary, "selected"), cb_packages)
  assert_eq(
    @frame.json_field(page_summary, "records_match_selection"),
    Some(Json::boolean(true)),
  )
  // Every entry exactly once, under that budget.
  let entries = cb_traverse(
    [
      "coverage",
      "--db",
      db,
      "--limit",
      "1000",
      "--max-output-bytes",
      budget.to_string(),
    ],
    "entries",
    cb_packages + 1,
    budget~,
  )
  let ids : Map[String, Unit] = Map([])
  for entry in entries {
    let id = @frame.json_string_field(entry, "entry_id").unwrap()
    assert_false(ids.contains(id))
    ids[id] = ()
  }
  assert_eq(ids.length(), cb_packages)
}

///|
test "coverage bound: aggregates page every group once and sum to the accounting" {
  let db = cb_setup()
  let summary = read_metadata(db).coverage_summary()
  let dimensions = [
    ("package", "by_package"),
    ("declaration-kind", "by_declaration_kind"),
    ("status", "by_status"),
    ("reason", "by_reason"),
  ]
  for case in dimensions {
    let (dimension, field) = case
    let expected = match @frame.json_field(summary, field) {
      Some(Json::Object(map)) => map
      _ => fail("no \{field}")
    }
    let groups = cb_traverse(
      [
        "coverage", "--db", db, "--group-by", dimension, "--limit", "97", "--max-output-bytes",
        "4000",
      ],
      "groups",
      200,
      budget=4000,
    )
    assert_eq(groups.length(), expected.length(), msg=dimension)
    let seen : Map[String, Unit] = Map([])
    let mut previous : String? = None
    for group in groups {
      let key = @frame.json_string_field(group, "key").unwrap()
      assert_false(seen.contains(key), msg=key)
      seen[key] = ()
      // Deterministic order: ascending keys.
      match previous {
        Some(p) => assert_true(p < key, msg="\{p} before \{key}")
        None => ()
      }
      previous = Some(key)
      let want = expected.get(key).unwrap()
      match want {
        Json::Number(n, ..) => assert_eq(cb_number(group, "count"), n.to_int())
        Json::Object(by_status) => {
          let mut total = 0
          for _, value in by_status {
            guard value is Json::Number(n, ..) else { fail("not a count") }
            total += n.to_int()
          }
          assert_eq(cb_number(group, "count"), total)
          assert_eq(@frame.json_field(group, "by_status"), Some(want))
        }
        _ => fail("unexpected accounting value")
      }
    }
  }
  // The package groups add up to the records.
  let packages = cb_traverse(
    ["coverage", "--db", db, "--group-by", "package", "--limit", "500"],
    "groups",
    10,
  )
  let mut sum = 0
  for group in packages {
    sum += cb_number(group, "count")
  }
  assert_eq(sum, cb_number(summary, "records"))
  // Non-ASCII package names are keys like any other.
  assert_true(
    packages
    .iter()
    .any(g => @frame.json_string_field(g, "key").unwrap_or("").contains("ü包")),
  )
}

///|
test "coverage bound: cursors are bound to mode, dimension, filter and dataset" {
  let db = cb_setup()
  let (_, entry_text, entry) = cb_json(["coverage", "--db", db, "--limit", "1"])
  guard entry is Some(entry) else { fail(entry_text) }
  let entry_cursor = @frame.json_string_field(entry, "next_cursor").unwrap()
  let (_, group_text, group) = cb_json([
    "coverage", "--db", db, "--group-by", "package", "--limit", "1",
  ])
  guard group is Some(group) else { fail(group_text) }
  let group_cursor = @frame.json_string_field(group, "next_cursor").unwrap()
  let refused = [
    ["coverage", "--db", db, "--group-by", "package", "--cursor", entry_cursor],
    ["coverage", "--db", db, "--cursor", group_cursor],
    ["coverage", "--db", db, "--group-by", "reason", "--cursor", group_cursor],
    [
      "coverage", "--db", db, "--group-by", "package", "--status", "partial", "--cursor",
      group_cursor,
    ],
    [
      "coverage",
      "--db",
      db,
      "--group-by",
      "package",
      "--cursor",
      group_cursor.replace(old="dataset-", new="dataset-0"),
    ],
    [
      "coverage",
      "--db",
      db,
      "--cursor",
      entry_cursor.replace(old="dataset-", new="dataset-0"),
    ],
  ]
  for args in refused {
    let (status, message) = acceptance_status(args)
    assert_true(status != 0, msg=args.join(" ") + " -> " + message)
  }
}

///|
test "coverage bound: budgets are exact at B-1, B and B+1" {
  let db = cb_setup()
  for
    base in [
      ["coverage", "--db", db, "--limit", "3"],
      ["coverage", "--db", db, "--group-by", "package", "--limit", "3"],
    ] {
    let (_, text) = acceptance_status(base)
    let b = cb_bytes(text)
    let with_budget = (budget : Int32) => {
      let args = base.copy()
      args.push("--max-output-bytes")
      args.push(budget.to_string())
      acceptance_status(args)
    }
    // At B and B+1 the same three items, byte for byte.
    assert_eq(with_budget(b), (0, text))
    assert_eq(with_budget(b + 1), (0, text))
    // At B-1 a shorter page that fits, and that still progresses.
    let (status, shorter) = with_budget(b - 1)
    assert_eq(status, 0)
    assert_true(cb_bytes(shorter) <= b - 1)
    let json = @dataset.parse_json(shorter)
    assert_eq(cb_number(json, "returned"), 2)
  }
}

///|
test "coverage bound: an entry or group that alone does not fit is refused" {
  let db = cb_setup()
  for
    args in [
      ["coverage", "--db", db, "--limit", "1", "--max-output-bytes", "700"],
      [
        "coverage", "--db", db, "--group-by", "package", "--limit", "1", "--max-output-bytes",
        "700",
      ],
    ] {
    let (status, message) = acceptance_status(args)
    assert_true(status != 0, msg=message)
    assert_true(message.contains("does not fit"), msg=message)
  }
}
