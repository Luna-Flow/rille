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
    "ledger", "query", "--db", db, "--ledger", ledger, "--max-output-bytes",
    "20",
  ])
  assert_true(refused != 0)
  assert_true(message.contains("max_output_bytes"))
  let (fits, page) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger, "--max-output-bytes",
    "4000",
  ])
  assert_eq(fits, 0)
  assert_true(page.length() <= 4000)
}
