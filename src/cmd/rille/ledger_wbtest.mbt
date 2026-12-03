// The ledger at the command line: init, append, replay, query and validate,
// including the refusals that keep a ledger honest.

///|
fn ledger_status(args : Array[String]) -> (Int32, String) {
  try run(args[:]) catch {
    e => (e.exit_status(), e.message())
  } noraise {
    output => (0, output)
  }
}

///|
fn ledger_remove_tree(path : String) -> Unit {
  if !@fs.path_exists(path) {
    return
  }
  let is_dir = @fs.is_dir(path) catch { _ => return }
  if is_dir {
    let entries = @fs.read_dir(path) catch { _ => return }
    for name in entries {
      ledger_remove_tree(path + "/" + name)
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
/// A fresh dataset and an initialized ledger for it.
fn ledger_setup(name : String) -> (String, String) raise {
  let root = "_build/ledger-tests/" + name
  ledger_remove_tree(root)
  let db = root + "/db"
  let ledger = root + "/ledger"
  let (status, _) = ledger_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "evidence", "--out", db, "--format", "summary",
  ])
  if status != 0 {
    fail("cannot build the dataset")
  }
  let (init_status, message) = ledger_status([
    "ledger", "init", "--db", db, "--out", ledger,
  ])
  if init_status != 0 {
    fail("cannot initialize the ledger: " + message)
  }
  (db, ledger)
}

///|
fn ledger_first_candidate(db : String) -> String raise {
  let (_, output) = ledger_status([
    "findings", "--db", db, "--format", "compact", "--limit", "1",
  ])
  match output.find("\"id\":\"cand-") {
    Some(index) => {
      let rest = output.clamped_view(start=index + 6).to_owned()
      match rest.find("\"") {
        Some(end) => rest[:end].to_owned()
        None => fail("no closing quote")
      }
    }
    None => fail("no candidate in the compact page")
  }
}

///|
fn ledger_write(name : String, text : String) -> String raise {
  let path = "_build/ledger-tests/input/" + name
  let dir = "_build/ledger-tests/input"
  if !@fs.path_exists(dir) {
    @fs.create_dir(dir)
  }
  @fs.write_string_to_file(path, text)
  path
}

///|
fn ledger_claim_json(candidate : String) -> String {
  let text =
    $|{
    $|  "claim_id": "claim-001",
    $|  "candidate_ids": ["\{candidate}"],
    $|  "root_cause_key": "changed-state",
    $|  "kind": "correctness",
    $|  "proposition": "the second test reads a changed value",
    $|  "locations": [
    $|    {"file": "src/semantics/semantics.mbt", "start": [13, 3], "end": [15, 4]}
    $|  ],
    $|  "assumptions": [],
    $|  "target_restrictions": ["native"],
    $|  "contract_refs": [],
    $|  "would_change_my_mind": "a proof that both tests see the same value",
    $|  "proposed_remedy": null
    $|}
  text
}

///|
fn ledger_evidence_json() -> String {
  let text =
    #|{
    #|  "claim_id": "claim-001",
    #|  "evidence_id": "ev-source-1",
    #|  "method": "source_read",
    #|  "statement": "the first test assigns current",
    #|  "artifact_refs": [],
    #|  "analyzer_evidence_ids": [],
    #|  "limitations": [],
    #|  "counterexample": null
    #|}
  text
}

///|
fn ledger_decision_json(judgment : String, reason : String) -> String {
  "{\"claim_id\": \"claim-001\", \"judgment\": \"" +
  judgment +
  "\", \"disposition\": \"no_change\", \"evidence_ids\": [\"ev-source-1\"], " +
  "\"reason\": \"" +
  reason +
  "\", \"reviewer\": \"maintainer\"}"
}

///|
/// Builds the claim, its evidence and one decision, returning the db and
/// ledger paths.
fn ledger_investigated(name : String) -> (String, String) raise {
  let (db, ledger) = ledger_setup(name)
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write(name + "-claim.json", ledger_claim_json(candidate))
  let evidence = ledger_write(name + "-evidence.json", ledger_evidence_json())
  let decision = ledger_write(
    name + "-decision.json",
    ledger_decision_json("proven", "reviewed against the source"),
  )
  let steps : Array[Array[String]] = [
    [
      "ledger", "annotate", "--db", db, "--ledger", ledger, "--id", candidate, "--state",
      "examined",
    ],
    ["ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim],
    ["ledger", "record", "--db", db, "--ledger", ledger, "--input", evidence],
    ["ledger", "decide", "--db", db, "--ledger", ledger, "--input", decision],
  ]
  for step in steps {
    let (status, message) = ledger_status(step)
    if status != 0 {
      fail("ledger step failed: " + message)
    }
  }
  (db, ledger)
}

///|
// oracle: A
test "ledger: init, append, replay, query and validate" {
  let (db, ledger) = ledger_investigated("happy")
  let (status, output) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger,
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"schema\":\"rille.ledger-query/1\""))
  assert_true(output.contains("\"state\":\"examined\""))
  assert_true(output.contains("\"claim_id\":\"claim-001\""))
  assert_true(output.contains("\"judgment\":\"proven\""))
  let (validated, report) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_eq(validated, 0)
  assert_true(report.contains("\"ok\":true"))
  assert_true(report.contains("\"events\":4"))
}

///|
// oracle: A
test "ledger: init refuses an existing ledger and one inside the dataset" {
  let (db, ledger) = ledger_setup("init")
  let (again, message) = ledger_status([
    "ledger", "init", "--db", db, "--out", ledger,
  ])
  assert_true(again != 0)
  assert_true(message.contains("already exists"))
  let (inside, inside_message) = ledger_status([
    "ledger",
    "init",
    "--db",
    db,
    "--out",
    db + "/ledger",
  ])
  assert_true(inside != 0)
  assert_true(inside_message.contains("may not live inside the dataset"))
}

///|
// oracle: A
test "ledger: the dataset bytes are unchanged by ledger writes" {
  let (db, ledger) = ledger_setup("immutable")
  let before = ledger_digest_of_tree(db)
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write("immutable-claim.json", ledger_claim_json(candidate))
  ignore(
    ledger_status([
      "ledger", "annotate", "--db", db, "--ledger", ledger, "--id", candidate, "--state",
      "investigating",
    ]),
  )
  ignore(
    ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
    ]),
  )
  let after = ledger_digest_of_tree(db)
  assert_eq(before, after)
}

///|
/// A digest over every file of a directory tree, path and content.
fn ledger_digest_of_tree(path : String) -> String {
  let buffer = StringBuilder()
  ledger_collect(path, "", buffer)
  @inventory.digest_text(buffer.to_string())
}

///|
fn ledger_collect(
  path : String,
  prefix : String,
  buffer : StringBuilder,
) -> Unit {
  let is_dir = @fs.is_dir(path) catch { _ => false }
  if is_dir {
    let entries = @fs.read_dir(path) catch { _ => [] }
    for name in entries {
      ledger_collect(path + "/" + name, prefix + "/" + name, buffer)
    }
  } else {
    let text = @fs.read_file_to_string(path) catch { _ => "" }
    buffer.write_string(prefix)
    buffer.write_char('\n')
    buffer.write_string(@inventory.digest_text(text))
    buffer.write_char('\n')
  }
}

///|
// oracle: A
test "ledger: a tampered event is refused" {
  let (db, ledger) = ledger_investigated("tamper")
  let path = ledger + "/events/000000000001.json"
  let text = @fs.read_file_to_string(path)
  @fs.write_string_to_file(
    path,
    text.replace(old="examined", new="investigating"),
  )
  let (status, message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(status != 0)
  assert_true(message.contains("does not match its content"))
}

///|
// oracle: A
test "ledger: a missing sequence breaks the chain" {
  let (db, ledger) = ledger_investigated("gap")
  @fs.remove_file(ledger + "/events/000000000002.json")
  let (status, message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(status != 0)
  assert_true(message.contains("broken event chain"))
}

///|
// oracle: A
test "ledger: a decision over unknown evidence is refused" {
  let (db, ledger) = ledger_setup("unknown-evidence")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write(
    "unknown-evidence-claim.json",
    ledger_claim_json(candidate),
  )
  ignore(
    ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
    ]),
  )
  let decision = ledger_write(
    "unknown-evidence-decision.json",
    ledger_decision_json("proven", "no evidence"),
  )
  let (status, message) = ledger_status([
    "ledger", "decide", "--db", db, "--ledger", ledger, "--input", decision,
  ])
  assert_true(status != 0)
  assert_true(message.contains("unknown evidence"))
}

///|
// oracle: A
test "ledger: a duplicated claim id is refused" {
  let (db, ledger) = ledger_setup("duplicate")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write("duplicate-claim.json", ledger_claim_json(candidate))
  let (first, _) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
  ])
  assert_eq(first, 0)
  let (second, message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
  ])
  assert_true(second != 0)
  assert_true(message.contains("already exists"))
}

///|
// oracle: A
test "ledger: a copied ledger names the wrong dataset" {
  let (_, ledger) = ledger_investigated("copied")
  let other_db = "_build/ledger-tests/copied/other-db"
  let (status, _) = ledger_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "alpha", "--profile",
    "evidence", "--out", other_db, "--format", "summary",
  ])
  assert_eq(status, 0)
  let (copied_status, message) = ledger_status([
    "ledger", "validate", "--db", other_db, "--ledger", ledger,
  ])
  assert_true(copied_status != 0)
  assert_true(message.contains("names dataset"))
}

///|
// oracle: A
test "ledger: the latest decision is effective and history is kept" {
  let (db, ledger) = ledger_investigated("redecision")
  let second = ledger_write(
    "redecision-2.json",
    ledger_decision_json("refuted", "the first test assigns current"),
  )
  let (status, _) = ledger_status([
    "ledger", "decide", "--db", db, "--ledger", ledger, "--input", second,
  ])
  assert_eq(status, 0)
  let (_, output) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger,
  ])
  assert_true(output.contains("\"judgment\":\"refuted\""))
  // Both decisions remain in the chain; the latest is the effective one.
  let (validated, report) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_eq(validated, 0)
  assert_true(report.contains("\"events\":5"))
}

///|
// oracle: A
test "ledger: a cursor from before an append is stale" {
  let (db, ledger) = ledger_investigated("stale")
  let (_, page) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger, "--limit", "1",
  ])
  let cursor = match page.find("\"next_cursor\":\"") {
    Some(index) => {
      let rest = page.clamped_view(start=index + 15).to_owned()
      match rest.find("\"") {
        Some(end) => rest[:end].to_owned()
        None => fail("no closing quote")
      }
    }
    None => fail("no cursor")
  }
  let candidate = ledger_first_candidate(db)
  ignore(
    ledger_status([
      "ledger", "annotate", "--db", db, "--ledger", ledger, "--id", candidate, "--state",
      "deferred", "--note", "waiting for a contract",
    ]),
  )
  let (status, message) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger, "--cursor", cursor,
  ])
  assert_true(status != 0)
  assert_true(message.contains("ledger head"))
}

///|
fn ledger_escape_evidence() -> String {
  let text =
    #|{
    #|  "claim_id": "claim-001",
    #|  "evidence_id": "ev-artifact",
    #|  "method": "source_read",
    #|  "statement": "an artifact outside the ledger",
    #|  "artifact_refs": [
    #|    {"path": "../outside.txt", "sha256": "0000000000000000000000000000000000000000000000000000000000000000"}
    #|  ],
    #|  "analyzer_evidence_ids": [],
    #|  "limitations": [],
    #|  "counterexample": null
    #|}
  text
}

///|
// oracle: A
test "ledger: an artifact path outside artifacts/ is refused" {
  let (db, ledger) = ledger_setup("escape")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write("escape-claim.json", ledger_claim_json(candidate))
  ignore(
    ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
    ]),
  )
  let evidence = ledger_write("escape-evidence.json", ledger_escape_evidence())
  let (status, message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", evidence,
  ])
  assert_true(status != 0)
  assert_true(message.contains("not under artifacts/"))
}

///|
fn ledger_source_claim_json() -> String {
  let text =
    #|{
    #|  "claim_id": "claim-source-001",
    #|  "candidate_ids": [],
    #|  "root_cause_key": "unscanned-copy",
    #|  "kind": "duplication",
    #|  "proposition": "two helpers in the module duplicate the same clamp",
    #|  "locations": [
    #|    {"file": "src/alpha/alpha.mbt", "start": [1, 1], "end": [7, 2]}
    #|  ],
    #|  "assumptions": [],
    #|  "target_restrictions": ["native"],
    #|  "contract_refs": [],
    #|  "would_change_my_mind": "a test that shows the two helpers differ",
    #|  "proposed_remedy": null
    #|}
  text
}

///|
// oracle: A
test "ledger: a source-only claim appears as a claim record" {
  let (db, ledger) = ledger_setup("source-claim")
  let path = ledger_write("source-claim.json", ledger_source_claim_json())
  let (status, message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", path,
  ])
  assert_eq(status, 0)
  ignore(message)
  let (queried, output) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger,
  ])
  assert_eq(queried, 0)
  assert_true(output.contains("\"type\":\"claim\""))
  assert_true(output.contains("\"id\":\"claim-source-001\""))
  let (validated, report) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_eq(validated, 0)
  assert_true(report.contains("\"ok\":true"))
}

///|
// oracle: A
test "ledger: an interrupted event write is detected" {
  let (db, ledger) = ledger_investigated("interrupted")
  let path = ledger + "/events/000000000003.json"
  let text = @fs.read_file_to_string(path)
  @fs.write_string_to_file(path, text[:text.length() / 2].to_owned())
  let (status, message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(status != 0)
  assert_true(message.contains("incomplete"))
}

///|
// oracle: A
test "ledger: a query page respects its byte budget" {
  let (db, ledger) = ledger_investigated("budget")
  let (refused, message) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger, "--max-output-bytes", "20",
  ])
  assert_true(refused != 0)
  assert_true(message.contains("max_output_bytes"))
  let (fits, page) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger, "--max-output-bytes", "4000",
  ])
  assert_eq(fits, 0)
  assert_true(page.length() <= 4000)
}

///|
/// A claim about one candidate, with an explicit source location.
fn ledger_claim_at(
  claim_id : String,
  candidate : String,
  file : String,
  start_line : Int32,
  start_col : Int32,
  end_line : Int32,
  end_col : Int32,
) -> String {
  let text =
    $|{
    $|  "claim_id": "\{claim_id}",
    $|  "candidate_ids": ["\{candidate}"],
    $|  "root_cause_key": "review-1",
    $|  "kind": "correctness",
    $|  "proposition": "a testable statement",
    $|  "locations": [
    $|    {"file": "\{file}", "start": [\{start_line}, \{start_col}], "end": [\{end_line}, \{end_col}]}
    $|  ],
    $|  "assumptions": [],
    $|  "target_restrictions": ["native"],
    $|  "contract_refs": [],
    $|  "would_change_my_mind": "a counterexample",
    $|  "proposed_remedy": null
    $|}
  text
}

///|
/// An analyzer_fact evidence record citing the given analyzer ids.
fn ledger_analyzer_evidence_json(
  claim_id : String,
  evidence_id : String,
  analyzer_ids : String,
) -> String {
  let text =
    $|{
    $|  "claim_id": "\{claim_id}",
    $|  "evidence_id": "\{evidence_id}",
    $|  "method": "analyzer_fact",
    $|  "statement": "the analyzer reports a proposition",
    $|  "artifact_refs": [],
    $|  "analyzer_evidence_ids": [\{analyzer_ids}],
    $|  "limitations": [],
    $|  "counterexample": null
    $|}
  text
}

///|
/// The first analyzer evidence id of a candidate, from the dataset itself.
fn ledger_first_evidence_id(db : String, candidate : String) -> String raise {
  let (status, output) = ledger_status([
    "inspect", "--db", db, "--id", candidate, "--view", "evidence",
  ])
  if status != 0 {
    fail("cannot inspect the candidate evidence")
  }
  match output.find("\"id\":\"ev-") {
    Some(index) => {
      let rest = output.clamped_view(start=index + 6).to_owned()
      match rest.find("\"") {
        Some(end) => rest[:end].to_owned()
        None => fail("no closing quote")
      }
    }
    None => fail("the candidate has no analyzer evidence")
  }
}

///|
/// The snapshot id inside a `ledger.json` text, for the forged-metadata test.
fn ledger_snapshot_of(text : String) -> String raise {
  let json = @dataset.parse_json(text)
  match json {
    Json::Object(map) =>
      match map.get("source_snapshot_id") {
        Some(Json::String(value)) => value
        _ => fail("no snapshot field")
      }
    _ => fail("ledger.json is not an object")
  }
}

///|
// oracle: A
test "ledger: a different dataset is refused on query and on append" {
  let (_, ledger) = ledger_investigated("r1b-foreign")
  let other_db = "_build/ledger-tests/r1b-foreign/other-db"
  let (scanned, _) = ledger_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--target",
    "js", "--profile", "evidence", "--out", other_db, "--format", "summary",
  ])
  assert_eq(scanned, 0)
  let before = ledger_digest_of_tree(ledger)
  let (queried, message) = ledger_status([
    "ledger", "query", "--db", other_db, "--ledger", ledger,
  ])
  assert_true(queried != 0)
  assert_true(message.contains("names dataset"))
  let candidate = ledger_first_candidate(other_db)
  let claim = ledger_write(
    "r1b-foreign-claim.json",
    ledger_claim_at(
      "claim-foreign", candidate, "src/alpha/alpha.mbt", 1, 1, 2, 2,
    ),
  )
  let (annotated, annotate_message) = ledger_status([
    "ledger", "annotate", "--db", other_db, "--ledger", ledger, "--id", candidate,
    "--state", "investigating",
  ])
  assert_true(annotated != 0)
  assert_true(annotate_message.contains("names dataset"))
  let (appended, append_message) = ledger_status([
    "ledger", "claim", "--db", other_db, "--ledger", ledger, "--input", claim,
  ])
  assert_true(appended != 0)
  assert_true(append_message.contains("names dataset"))
  assert_eq(ledger_digest_of_tree(ledger), before)
}

///|
// oracle: A
test "ledger: a forged snapshot is refused" {
  let (db, ledger) = ledger_investigated("r1b-forged")
  let path = ledger + "/ledger.json"
  let original = @fs.read_file_to_string(path)
  let snapshot = ledger_snapshot_of(original)
  @fs.write_string_to_file(
    path,
    original.replace(old=snapshot, new="snapshot-forged"),
  )
  let (status, message) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger,
  ])
  assert_true(status != 0)
  assert_true(message.contains("source snapshot"))
  @fs.write_string_to_file(path, original)
}

///|
// oracle: A
test "ledger: unknown candidates, source paths and coordinates are refused" {
  let (db, ledger) = ledger_setup("r1b-references")
  let candidate = ledger_first_candidate(db)
  let before = ledger_digest_of_tree(ledger)
  let (annotated, annotate_message) = ledger_status([
    "ledger", "annotate", "--db", db, "--ledger", ledger, "--id", "cand-not-in-this-dataset",
    "--state", "investigating",
  ])
  assert_true(annotated != 0)
  assert_true(annotate_message.contains("unknown candidate"))
  let unknown_claim = ledger_write(
    "r1b-unknown-candidate.json",
    ledger_claim_at(
      "claim-unknown", "cand-not-in-this-dataset", "src/semantics/semantics.mbt",
      1, 1, 2, 2,
    ),
  )
  let (claimed, claim_message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", unknown_claim,
  ])
  assert_true(claimed != 0)
  assert_true(claim_message.contains("unknown candidate"))
  let outside = ledger_write(
    "r1b-outside.json",
    ledger_claim_at("claim-outside", candidate, "moon.mod", 1, 1, 2, 2),
  )
  let (outside_status, outside_message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", outside,
  ])
  assert_true(outside_status != 0)
  assert_true(outside_message.contains("not a source input"))
  let reversed = ledger_write(
    "r1b-reversed.json",
    ledger_claim_at(
      "claim-reversed", candidate, "src/semantics/semantics.mbt", 9, 3, 4, 2,
    ),
  )
  let (reversed_status, reversed_message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", reversed,
  ])
  assert_true(reversed_status != 0)
  assert_true(reversed_message.contains("reversed"))
  assert_eq(ledger_digest_of_tree(ledger), before)
}

///|
// oracle: A
test "ledger: analyzer evidence must resolve to real records" {
  let (db, ledger) = ledger_setup("r1b-analyzer")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write(
    "r1b-analyzer-claim.json",
    ledger_claim_at(
      "claim-analyzer", candidate, "src/semantics/semantics.mbt", 13, 3, 15, 4,
    ),
  )
  let (claimed, _) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
  ])
  assert_eq(claimed, 0)
  let before = ledger_digest_of_tree(ledger)
  let bogus = ledger_write(
    "r1b-analyzer-bogus.json",
    ledger_analyzer_evidence_json(
      "claim-analyzer", "ev-bogus", "\"ev-does-not-exist\"",
    ),
  )
  let (bogus_status, bogus_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", bogus,
  ])
  assert_true(bogus_status != 0)
  assert_true(bogus_message.contains("unknown analyzer evidence"))
  let (_, page) = ledger_status([
    "findings", "--db", db, "--format", "compact", "--limit", "5",
  ])
  let ids = compact_cli_ids(page)
  if ids.length() < 2 {
    fail("the fixture needs two candidates")
  }
  let other = if ids[0] == candidate { ids[1] } else { ids[0] }
  let foreign = ledger_first_evidence_id(db, other)
  let crossed = ledger_write(
    "r1b-analyzer-crossed.json",
    ledger_analyzer_evidence_json(
      "claim-analyzer",
      "ev-crossed",
      "\"" + foreign + "\"",
    ),
  )
  let (crossed_status, crossed_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", crossed,
  ])
  assert_true(crossed_status != 0)
  assert_true(crossed_message.contains("not to the claim"))
  assert_eq(ledger_digest_of_tree(ledger), before)
}

///|
/// An evidence record citing one artifact path and digest.
fn ledger_artifact_evidence(
  claim_id : String,
  evidence_id : String,
  path : String,
  sha256 : String,
) -> String {
  let text =
    $|{
    $|  "claim_id": "\{claim_id}",
    $|  "evidence_id": "\{evidence_id}",
    $|  "method": "source_read",
    $|  "statement": "the artifact records the observation",
    $|  "artifact_refs": [{"path": "\{path}", "sha256": "\{sha256}"}],
    $|  "analyzer_evidence_ids": [],
    $|  "limitations": [],
    $|  "counterexample": null
    $|}
  text
}

///|
// oracle: A
test "ledger: every path alias and overlap is refused before writing" {
  let root = "_build/ledger-tests/r1c-paths"
  ledger_remove_tree(root)
  let (db, ledger) = ledger_setup("r1c-paths")
  let cases : Array[(String, String, String)] = [
    (db, db + "/ledger", "may not live inside the dataset"),
    (db, "_build/ledger-tests/r1c-paths", "may not live inside the ledger"),
    (db, root + "/./ledger2", "not normalized"),
    (db, root + "/x/../ledger3", "not normalized"),
    (db, "/absolute/ledger", "must both be absolute or both relative"),
    (db, root + "\\ledger4", "backslashes"),
    (db, "C:/ledger5", "drive"),
  ]
  for entry in cases {
    let (case_db, case_ledger, expected) = entry
    let (status, message) = ledger_status([
      "ledger", "init", "--db", case_db, "--out", case_ledger,
    ])
    assert_true(status != 0)
    assert_true(message.contains(expected))
  }
  assert_true(!@fs.path_exists(root + "/ledger2"))
  assert_true(!@fs.path_exists(root + "/ledger3"))
  let overlapping : Array[Array[String]] = [
    [
      "ledger",
      "annotate",
      "--db",
      db,
      "--ledger",
      db + "/ledger",
      "--id",
      "x",
      "--state",
      "investigating",
    ],
    ["ledger", "claim", "--db", db, "--ledger", db + "/ledger", "--input", "x"],
    ["ledger", "query", "--db", db, "--ledger", db + "/ledger"],
    ["ledger", "validate", "--db", db, "--ledger", db + "/ledger"],
  ]
  for args in overlapping {
    let (status, message) = ledger_status(args)
    assert_true(status != 0)
    assert_true(message.contains("may not live inside the dataset"))
  }
  ignore(ledger)
}

///|
// oracle: A
test "ledger: an event file must carry its own sequence in its name" {
  let (db, ledger) = ledger_investigated("r1c-event-name")
  let from = ledger + "/events/000000000001.json"
  let to = ledger + "/events/000000000009.json"
  let text = @fs.read_file_to_string(from)
  @fs.write_string_to_file(to, text)
  @fs.remove_file(from)
  let (renamed, renamed_message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(renamed != 0)
  assert_true(renamed_message.contains("holds sequence"))
  @fs.remove_file(to)
  @fs.write_string_to_file(from, text)
  let stray = ledger + "/events/notes.json"
  @fs.write_string_to_file(stray, "{}\n")
  let (with_stray, stray_message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(with_stray != 0)
  assert_true(stray_message.contains("not twelve digits"))
  @fs.remove_file(stray)
  let short = ledger + "/events/1.json"
  @fs.write_string_to_file(short, text)
  let (with_short, short_message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(with_short != 0)
  assert_true(short_message.contains("not twelve digits"))
  @fs.remove_file(short)
}

///|
// oracle: A
test "ledger: artifacts are read exactly, by path and digest" {
  let (db, ledger) = ledger_setup("r1c-artifacts")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write(
    "r1c-artifacts-claim.json",
    ledger_claim_at(
      "claim-artifacts", candidate, "src/semantics/semantics.mbt", 13, 3, 15, 4,
    ),
  )
  let (claimed, _) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
  ])
  assert_eq(claimed, 0)
  let nested = ledger + "/artifacts/run/output.txt"
  @fs.create_dir(ledger + "/artifacts") catch {
    _ => ()
  }
  @fs.create_dir(ledger + "/artifacts/run") catch {
    _ => ()
  }
  @fs.write_string_to_file(nested, "a recorded observation\n")
  let content = "a recorded observation\n"
  let digest = @inventory.digest_text(content)
  let good = ledger_write(
    "r1c-artifacts-good.json",
    ledger_artifact_evidence(
      "claim-artifacts", "ev-nested", "artifacts/run/output.txt", digest,
    ),
  )
  let (recorded, record_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", good,
  ])
  assert_eq(recorded, 0)
  ignore(record_message)
  let (validated, _) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_eq(validated, 0)
  let empty_path = ledger + "/artifacts/empty.txt"
  @fs.write_string_to_file(empty_path, "")
  let empty_digest = @inventory.digest_text("")
  let empty = ledger_write(
    "r1c-artifacts-empty.json",
    ledger_artifact_evidence(
      "claim-artifacts", "ev-empty", "artifacts/empty.txt", empty_digest,
    ),
  )
  let (empty_status, empty_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", empty,
  ])
  assert_eq(empty_status, 0)
  ignore(empty_message)
  let missing = ledger_write(
    "r1c-artifacts-missing.json",
    ledger_artifact_evidence(
      "claim-artifacts", "ev-missing", "artifacts/absent.txt", empty_digest,
    ),
  )
  let (missing_status, missing_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", missing,
  ])
  assert_true(missing_status != 0)
  assert_true(missing_message.contains("unreadable artifact"))
  let wrong = ledger_write(
    "r1c-artifacts-wrong.json",
    ledger_artifact_evidence(
      "claim-artifacts", "ev-wrong", "artifacts/run/output.txt", "0000000000000000000000000000000000000000000000000000000000000000",
    ),
  )
  let (wrong_status, wrong_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", wrong,
  ])
  assert_true(wrong_status != 0)
  assert_true(wrong_message.contains("does not match"))
  let binary = ledger + "/artifacts/binary.bin"
  @fs.write_bytes_to_file(binary, b"\xff\xfe\x00")
  let binary_record = ledger_write(
    "r1c-artifacts-binary.json",
    ledger_artifact_evidence(
      "claim-artifacts", "ev-binary", "artifacts/binary.bin", empty_digest,
    ),
  )
  let (binary_status, binary_message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", binary_record,
  ])
  assert_true(binary_status != 0)
  assert_true(binary_message.contains("not UTF-8"))
}

///|
// oracle: A
test "ledger: a duplicate artifact reference is refused" {
  let (db, ledger) = ledger_setup("r1c-duplicate")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write(
    "r1c-duplicate-claim.json",
    ledger_claim_at(
      "claim-duplicate", candidate, "src/semantics/semantics.mbt", 13, 3, 15, 4,
    ),
  )
  ignore(
    ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
    ]),
  )
  @fs.create_dir(ledger + "/artifacts") catch {
    _ => ()
  }
  @fs.write_string_to_file(ledger + "/artifacts/x.txt", "x")
  let digest = @inventory.digest_text("x")
  let text =
    $|{
    $|  "claim_id": "claim-duplicate",
    $|  "evidence_id": "ev-duplicate",
    $|  "method": "source_read",
    $|  "statement": "two references to one artifact",
    $|  "artifact_refs": [
    $|    {"path": "artifacts/x.txt", "sha256": "\{digest}"},
    $|    {"path": "artifacts/x.txt", "sha256": "\{digest}"}
    $|  ],
    $|  "analyzer_evidence_ids": [],
    $|  "limitations": [],
    $|  "counterexample": null
    $|}
  let path = ledger_write("r1c-duplicate-evidence.json", text)
  let before = ledger_digest_of_tree(ledger)
  let (status, message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", path,
  ])
  assert_true(status != 0)
  assert_true(message.contains("referenced twice"))
  assert_eq(ledger_digest_of_tree(ledger), before)
}

///|
// oracle: A
test "ledger: an uppercase digest is refused" {
  let (db, ledger) = ledger_setup("r1c-uppercase")
  let candidate = ledger_first_candidate(db)
  let claim = ledger_write(
    "r1c-uppercase-claim.json",
    ledger_claim_at(
      "claim-uppercase", candidate, "src/semantics/semantics.mbt", 13, 3, 15, 4,
    ),
  )
  ignore(
    ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
    ]),
  )
  @fs.create_dir(ledger + "/artifacts") catch {
    _ => ()
  }
  @fs.write_string_to_file(ledger + "/artifacts/y.txt", "y")
  let digest = @inventory.digest_text("y").to_upper()
  let path = ledger_write(
    "r1c-uppercase-evidence.json",
    ledger_artifact_evidence(
      "claim-uppercase", "ev-uppercase", "artifacts/y.txt", digest,
    ),
  )
  let (status, message) = ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", path,
  ])
  assert_true(status != 0)
  assert_true(message.contains("lowercase 64-digit SHA-256"))
}
