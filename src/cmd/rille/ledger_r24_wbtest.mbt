// R2-4 at the command line: source references, the one analyzer evidence
// reader, and a re-sealed event chain. Every refusal leaves the ledger bytes
// unchanged.

///|
/// A dataset, a ledger and one valid claim `claim-r24` over the first
/// candidate. `before_init` may change the dataset before the ledger binds to
/// it.
fn r24_setup(
  name : String,
  before_init~ : (String, String) -> Unit raise = (_, _) => (),
) -> (String, String, String) raise {
  let root = "_build/ledger-tests/" + name
  test_remove_tree(root)
  let db = root + "/db"
  let ledger = root + "/ledger"
  let (status, _) = ledger_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "evidence", "--out", db, "--format", "summary",
  ])
  if status != 0 {
    fail("cannot build the dataset")
  }
  let candidate = ledger_first_candidate(db)
  before_init(db, candidate)
  let (init_status, init_message) = ledger_status([
    "ledger", "init", "--db", db, "--out", ledger,
  ])
  if init_status != 0 {
    fail("cannot initialize the ledger: " + init_message)
  }
  let claim = ledger_write(
    name + "-claim.json",
    ledger_claim_at(
      "claim-r24", candidate, "src/semantics/semantics.mbt", 13, 3, 15, 4,
    ),
  )
  let (claimed, message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
  ])
  if claimed != 0 {
    fail("cannot append the claim: " + message)
  }
  (db, ledger, candidate)
}

///|
fn r24_analyzer(
  evidence_id : String,
  relation : String,
  analyzer_id : String,
  source_refs~ : String = "",
) -> String {
  let text =
    $|{
    $|  "claim_id": "claim-r24",
    $|  "evidence_id": "\{evidence_id}",
    $|  "method": "analyzer_fact",
    $|  "relation": "\{relation}",
    $|  "statement": "the analyzer record is cited as it stands",
    $|  "artifact_refs": [],
    $|  "analyzer_evidence_ids": ["\{analyzer_id}"],
    $|  "source_refs": [\{source_refs}],
    $|  "limitations": [],
    $|  "counterexample": null
    $|}
  text
}

///|
fn r24_record(
  db : String,
  ledger : String,
  name : String,
  text : String,
) -> (Int32, String) raise {
  let input = ledger_write(name, text)
  ledger_status([
    "ledger", "record", "--db", db, "--ledger", ledger, "--input", input,
  ])
}

///|
fn r24_evidence_path(candidate : String) -> String {
  "evidence/" + candidate.clamped_view(start=5).to_owned() + ".jsonl"
}

///|
/// The stored evidence lines of a candidate, in file order.
fn r24_evidence_lines(db : String, candidate : String) -> Array[String] raise {
  let text = @fs.read_file_to_string(db + "/" + r24_evidence_path(candidate))
  text
  .split("\n")
  .filter(line => line != "")
  .map(line => line.to_owned())
  .collect()
}

///|
/// The record id and machine judgment of one stored evidence line.
fn r24_judgment(line : String) -> (String, String) raise {
  let record = @dataset.parse_json(line)
  let id = match @frame.json_string_field(record, "id") {
    Some(id) => id
    None => fail("an evidence record has no id")
  }
  match @frame.json_field(record, "judgment") {
    Some(judgment) =>
      match @frame.json_string_field(judgment, "judgment") {
        Some(text) => (id, text)
        None => fail("a judgment has no label")
      }
    None => fail("an evidence record has no judgment")
  }
}

///|
/// Replaces one artifact of the dataset and re-seals its manifest entry, so
/// the bytes, digest and record count all check: only the reader's own
/// validation can refuse the content.
fn r24_reseal(db : String, path : String, lines : Array[String]) -> Unit raise {
  let text = lines.join("\n") + "\n"
  @fs.write_string_to_file(db + "/" + path, text)
  let manifest_path = db + "/manifest.json"
  let manifest = @dataset.parse_json(@fs.read_file_to_string(manifest_path))
  guard manifest is Json::Object(map) else { fail("the manifest is no object") }
  guard map.get("artifacts") is Some(Json::Array(artifacts)) else {
    fail("the manifest lists no artifacts")
  }
  let mut found = false
  for artifact in artifacts {
    guard artifact is Json::Object(entry) else { continue }
    if entry.get("path") is Some(Json::String(p)) && p == path {
      entry["sha256"] = Json::string(@inventory.digest_text(text))
      entry["bytes"] = Json::number(@utf8.encode(text).length().to_double())
      entry["records"] = Json::number(lines.length().to_double())
      found = true
    }
  }
  if !found {
    fail("the manifest does not list " + path)
  }
  let problems : Array[String] = []
  guard @dataset.stored_manifest(manifest, problems) is Some(stored) else {
    fail("the re-sealed manifest does not decode: " + problems.join("; "))
  }
  map["dataset_id"] = Json::string(
    @dataset.dataset_revision(stored.analysis_key, stored.refs),
  )
  @fs.write_string_to_file(manifest_path, manifest.stringify(indent=2) + "\n")
}

///|
// oracle: A
test "ledger: a cited analyzer fact keeps its exact machine judgment" {
  let (db, ledger, candidate) = r24_setup("r24-judgment")
  let judged = r24_evidence_lines(db, candidate).map(r24_judgment)
  let first = (label : String) => {
    for pair in judged {
      if pair.1 == label {
        return Some(pair.0)
      }
    }
    None
  }
  guard first("unknown") is Some(unknown) else {
    fail("the fixture needs an unknown record")
  }
  guard first("proven") is Some(proven) else {
    fail("the fixture needs a proven record")
  }
  let before = ledger_digest_of_tree(ledger)
  // An unknown record supports nothing, and a proven one contradicts nothing.
  let (raised, raised_message) = r24_record(
    db,
    ledger,
    "r24-unknown-supports.json",
    r24_analyzer("ev-unknown-supports", "supports", unknown),
  )
  assert_true(raised != 0)
  assert_true(raised_message.contains("whose machine judgment is unknown"))
  let (flipped, flipped_message) = r24_record(
    db,
    ledger,
    "r24-proven-contradicts.json",
    r24_analyzer(
      "ev-proven-contradicts",
      "contradicts",
      proven,
      source_refs="{\"file\": \"src/semantics/semantics.mbt\", \"start\": [13, 3], \"end\": [15, 4]}",
    ),
  )
  assert_true(flipped != 0)
  assert_true(
    flipped_message.contains("whose machine judgment is proven"),
    msg=flipped_message,
  )
  assert_eq(ledger_digest_of_tree(ledger), before)
  // The exact judgments are accepted as they stand.
  let (cited, cited_message) = r24_record(
    db,
    ledger,
    "r24-unknown-inconclusive.json",
    r24_analyzer("ev-unknown-inconclusive", "inconclusive", unknown),
  )
  assert_eq(cited, 0, msg=cited_message)
  let (supported, supported_message) = r24_record(
    db,
    ledger,
    "r24-proven-supports.json",
    r24_analyzer("ev-proven-supports", "supports", proven),
  )
  assert_eq(supported, 0, msg=supported_message)
}

///|
// oracle: A
test "ledger: re-sealed analyzer records are validated, not trusted" {
  let cases : Array[(String, (Array[String], String) -> Array[String] raise)] = [
    ("duplicate", (lines, _) => lines + [lines[0]]),
    ("missing", (lines, _) => lines[1:].to_owned()),
    (
      "foreign",
      (lines, candidate) => {
        let copy = lines.copy()
        copy[0] = lines[0].replace(
          old="\"candidate\":\"" + candidate + "\"",
          new="\"candidate\":\"cand-" + "0".repeat(64) + "\"",
        )
        copy
      },
    ),
    (
      "judgment",
      (lines, _) => {
        let copy = lines.copy()
        copy[0] = lines[0].replace(
          old="\"judgment\":{\"judgment\":\"",
          new="\"judgment\":{\"judgment\":\"x-",
        )
        copy
      },
    ),
    (
      "model",
      (lines, _) => {
        let copy = lines.copy()
        copy[0] = lines[0].replace(old="6:native", new="6:wasmgc")
        copy
      },
    ),
  ]
  for case in cases {
    let (label, tamper) = case
    let cited_id : Ref[String] = Ref("")
    let (db, ledger, _) = r24_setup("r24-reseal-" + label, before_init=(
      db,
      candidate,
    ) => {
      let lines = r24_evidence_lines(db, candidate)
      cited_id.val = r24_judgment(lines[1]).0
      let tampered = tamper(lines, candidate)
      assert_true(tampered != lines, msg="the \{label} case changes nothing")
      r24_reseal(db, r24_evidence_path(candidate), tampered)
    })
    let cited = cited_id.val
    let before = ledger_digest_of_tree(ledger)
    let (status, message) = r24_record(
      db,
      ledger,
      "r24-reseal-" + label + ".json",
      r24_analyzer("ev-reseal-" + label, "inconclusive", cited),
    )
    assert_true(status != 0, msg="the \{label} artifact was accepted")
    assert_true(
      message.contains("does not validate"),
      msg="\{label}: \{message}",
    )
    assert_eq(ledger_digest_of_tree(ledger), before)
    let (validated, _) = ledger_status([
      "ledger", "validate", "--db", db, "--ledger", ledger,
    ])
    assert_true(validated != 0, msg="\{label}: validate accepted the dataset")
  }
}

///|
// oracle: A
test "ledger: coordinates below 1 and unknown sources are refused" {
  let (db, ledger, candidate) = r24_setup("r24-coordinates")
  let before = ledger_digest_of_tree(ledger)
  let refused = (
    name : String,
    file : String,
    start : (Int32, Int32),
    end : (Int32, Int32),
  ) => {
    let input = ledger_write(
      name,
      ledger_claim_at(
        "claim-" + name,
        candidate,
        file,
        start.0,
        start.1,
        end.0,
        end.1,
      ),
    )
    let (status, message) = ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", input,
    ])
    (status != 0, message)
  }
  let semantics = "src/semantics/semantics.mbt"
  for
    case in [
      ("r24-line0", semantics, (0, 1), (2, 1), "below 1"),
      ("r24-col0", semantics, (1, 0), (2, 1), "below 1"),
      ("r24-endcol0", semantics, (1, 1), (2, 0), "below 1"),
      ("r24-negative", semantics, (-3, 1), (2, 1), "non-negative"),
      ("r24-reversed-col", semantics, (4, 9), (4, 2), "reversed"),
      (
        "r24-nofile",
        "src/semantics/absent.mbt",
        (1, 1),
        (1, 2),
        "not a source input",
      ),
    ] {
    let (name, file, start, end, expected) = case
    let (was_refused, message) = refused(name, file, start, end)
    assert_true(was_refused, msg="\{name} was accepted")
    assert_true(message.contains(expected), msg="\{name}: \{message}")
  }
  assert_eq(ledger_digest_of_tree(ledger), before)
}

///|
// oracle: A
test "ledger validate: source bounds are verified only with --module" {
  let (db, ledger, _) = r24_setup("r24-assurance")
  let (plain, plain_output) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_eq(plain, 0, msg=plain_output)
  assert_true(plain_output.contains("\"source_bounds_verified\":false"))
  assert_true(
    plain_output.contains(
      "\"source_reference_validation\":\"manifest_paths_and_coordinate_shape_only\"",
    ),
  )
  let (checked, checked_output) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger, "--module", "testdata/acceptance/repo",
  ])
  assert_eq(checked, 0, msg=checked_output)
  assert_true(checked_output.contains("\"source_bounds_verified\":true"))
  assert_true(
    checked_output.contains(
      "\"source_reference_validation\":\"source_text_bounds_against_stored_digests\"",
    ),
  )
  // `--module` belongs to validate only.
  let (queried, query_message) = ledger_status([
    "ledger", "query", "--db", db, "--ledger", ledger, "--module", "testdata/acceptance/repo",
  ])
  assert_true(queried != 0)
  assert_true(query_message.contains("--module"))
}

///|
// oracle: A
test "ledger validate --module: out-of-range positions fail, an empty range holds" {
  let cases : Array[(String, (Int32, Int32), (Int32, Int32), String?)] = [
    ("r24-past-end", (900, 1), (901, 1), Some("the file has")),
    ("r24-wide", (13, 500), (13, 501), Some("column 500")),
    ("r24-empty", (13, 1), (13, 1), None),
  ]
  for case in cases {
    let (name, start, end, expected) = case
    let (db, ledger) = ledger_setup(name)
    let candidate = ledger_first_candidate(db)
    let input = ledger_write(
      name + ".json",
      ledger_claim_at(
        "claim-" + name,
        candidate,
        "src/semantics/semantics.mbt",
        start.0,
        start.1,
        end.0,
        end.1,
      ),
    )
    // Without the source text the shape is all that can be checked.
    let (appended, append_message) = ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", input,
    ])
    assert_eq(appended, 0, msg=append_message)
    let (status, output) = ledger_status([
      "ledger", "validate", "--db", db, "--ledger", ledger, "--module", "testdata/acceptance/repo",
    ])
    match expected {
      Some(text) => {
        assert_true(status != 0, msg="\{name} validated")
        assert_true(output.contains(text), msg="\{name}: \{output}")
      }
      None => assert_eq(status, 0, msg="\{name}: \{output}")
    }
  }
}

///|
// oracle: A
test "ledger validate --module: a changed, missing or non-UTF-8 source fails" {
  let (db, ledger, _) = r24_setup("r24-root")
  let root = "_build/ledger-tests/r24-root/module"
  let source = "testdata/acceptance/repo"
  let cited = "src/semantics/semantics.mbt"
  let mod_text = @fs.read_file_to_string(source + "/moon.mod")
  let cited_text = @fs.read_file_to_string(source + "/" + cited)
  let restore = () => {
    for dir in [root, root + "/src", root + "/src/semantics"] {
      if !@fs.path_exists(dir) {
        @fs.create_dir(dir)
      }
    }
    @fs.write_string_to_file(root + "/moon.mod", mod_text)
    @fs.write_string_to_file(root + "/" + cited, cited_text)
  }
  let validate = () => {
    ledger_status([
      "ledger", "validate", "--db", db, "--ledger", ledger, "--module", root,
    ])
  }
  restore()
  let (exact, exact_output) = validate()
  assert_eq(exact, 0, msg=exact_output)
  // A cited file whose bytes differ from the snapshot.
  @fs.write_string_to_file(root + "/" + cited, cited_text + "\n// changed\n")
  let (changed, changed_message) = validate()
  assert_true(changed != 0)
  assert_true(changed_message.contains("differs from the dataset's source"))
  // Another module root.
  restore()
  @fs.write_string_to_file(root + "/moon.mod", mod_text + "\n")
  let (other, other_message) = validate()
  assert_true(other != 0)
  assert_true(other_message.contains("moon.mod differs"))
  // An unreadable cited file.
  restore()
  @fs.remove_file(root + "/" + cited)
  let (missing, missing_message) = validate()
  assert_true(missing != 0)
  assert_true(missing_message.contains("cannot read"))
  // Bytes that are not UTF-8.
  restore()
  @fs.write_bytes_to_file(root + "/" + cited, b"\xff\xfe")
  let (binary, binary_message) = validate()
  assert_true(binary != 0)
  assert_true(binary_message.contains("is not UTF-8"))
}

///|
/// Rewrites every event of a ledger after `edit` changes one payload, and
/// re-seals the chain: each `prev` and `event_id` is recomputed, so only a
/// check against the dataset can find the forgery.
fn r24_reseal_chain(
  ledger : String,
  seq : Int32,
  edit : (Json) -> Json,
) -> Unit raise {
  let mut prev : String? = None
  let mut n = 1
  while @fs.path_exists(ledger + "/" + @ledger.event_path(n)) {
    let path = ledger + "/" + @ledger.event_path(n)
    let event = @dataset.parse_json(@fs.read_file_to_string(path))
    guard event is Json::Object(map) else { fail("an event is no object") }
    let payload = match map.get("payload") {
      Some(payload) => if n == seq { edit(payload) } else { payload }
      None => fail("an event has no payload")
    }
    let dataset_id = @frame.json_string_field(event, "dataset_id").unwrap_or("")
    let kind = @frame.json_string_field(event, "type").unwrap_or("")
    let id = @ledger.event_id_of(n, prev, dataset_id, kind, payload)
    map["payload"] = payload
    map["prev"] = match prev {
      Some(text) => Json::string(text)
      None => Json::null()
    }
    map["event_id"] = Json::string(id)
    @fs.write_string_to_file(path, event.stringify(indent=2) + "\n")
    prev = Some(id)
    n += 1
  }
}

///|
// oracle: A
test "ledger: a re-sealed chain with a forged reference is refused" {
  let (db, ledger) = ledger_investigated("r24-forged-chain")
  // Event 1 annotates the first candidate; point it at one the dataset lacks.
  r24_reseal_chain(ledger, 1, payload => {
    guard payload is Json::Object(map) else { return payload }
    let copy = Map::from_array(map.to_array())
    copy["candidate_id"] = Json::string("cand-" + "f".repeat(64))
    Json::object(copy)
  })
  let (status, message) = ledger_status([
    "ledger", "validate", "--db", db, "--ledger", ledger,
  ])
  assert_true(status != 0, msg=message)
  assert_false(message.contains("does not match its content"))
  assert_true(message.contains("unknown candidate"), msg=message)
}
