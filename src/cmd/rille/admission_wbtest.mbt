// Semantic admission across consumers. A well-formed record of a withdrawn
// semantic model stays readable, but neither the rewrite planner nor a ledger
// analyzer fact may treat its judgment as decisive; structural observations
// keep their own judgment.

///|
/// Rewrites a dataset as if a semantic model `version` had produced it: the
/// version text in every artifact and the manifest, then the configuration id,
/// the analysis key every artifact quotes, each artifact's digest and the
/// dataset id. The analysis itself is unchanged, so only the version differs.
fn adm_rekey(db : String, version : String) -> Unit raise {
  let manifest_path = db + "/manifest.json"
  let current = "semantic-local/4"
  if version.length() != current.length() {
    fail("the version must keep the byte length of the frames")
  }
  let manifest_text = @fs.read_file_to_string(manifest_path).replace_all(
    old=current,
    new=version,
  )
  let manifest = @dataset.parse_json(manifest_text)
  guard manifest is Json::Object(map) else { fail("the manifest is no object") }
  let old_key = match map.get("analysis_key") {
    Some(Json::String(key)) => key
    _ => fail("the manifest has no analysis key")
  }
  let problems : Array[String] = []
  guard @dataset.stored_manifest(manifest, problems) is Some(stored) else {
    fail("the manifest does not decode: " + problems.join("; "))
  }
  let new_key = @dataset.analysis_key(
    stored.source_inputs.id(),
    stored.configuration.id(),
  )
  map["analysis_key"] = Json::string(new_key)
  guard map.get("artifacts") is Some(Json::Array(artifacts)) else {
    fail("the manifest lists no artifacts")
  }
  for artifact in artifacts {
    guard artifact is Json::Object(entry) else { continue }
    guard entry.get("path") is Some(Json::String(path)) else { continue }
    let file = db + "/" + path
    let text = @fs.read_file_to_string(file)
      .replace_all(old=current, new=version)
      .replace_all(old=old_key, new=new_key)
    @fs.write_string_to_file(file, text)
    entry["sha256"] = Json::string(@inventory.digest_text(text))
    entry["bytes"] = Json::number(@utf8.encode(text).length().to_double())
  }
  guard @dataset.stored_manifest(manifest, problems) is Some(resealed) else {
    fail("the re-keyed manifest does not decode: " + problems.join("; "))
  }
  map["dataset_id"] = Json::string(
    @dataset.dataset_revision(resealed.analysis_key, resealed.refs),
  )
  @fs.write_string_to_file(manifest_path, manifest.stringify(indent=2) + "\n")
}

///|
/// The id of the first record of `candidate` stating `proposition` with
/// `judgment`.
fn adm_record(
  db : String,
  candidate : String,
  proposition : String,
  judgment : String,
) -> String raise {
  for line in src_evidence_lines(db, candidate) {
    let (id, label) = src_judgment(line)
    let record = @dataset.parse_json(line)
    if label == judgment &&
      @frame.json_string_field(record, "proposition") == Some(proposition) {
      return id
    }
  }
  fail("no \{judgment} \{proposition} record")
}

///|
/// A ledger over `db` with one claim `claim-adm` about `candidate`.
fn adm_ledger(db : String, candidate : String, name : String) -> String raise {
  let ledger = db + "-ledger"
  test_remove_tree(ledger)
  let (status, message) = ledger_status([
    "ledger", "init", "--db", db, "--out", ledger,
  ])
  if status != 0 {
    fail("cannot initialize the ledger: " + message)
  }
  let claim = ledger_write(
    name + "-claim.json",
    ledger_claim_at(
      "claim-adm", candidate, "src/models/models.mbt", 6, 1, 14, 2,
    ),
  )
  let (claimed, claim_message) = ledger_status([
    "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
  ])
  if claimed != 0 {
    fail("cannot append the claim: " + claim_message)
  }
  ledger
}

///|
fn adm_fact(
  evidence_id : String,
  relation : String,
  analyzer_id : String,
  source_refs~ : String = "",
) -> String {
  src_analyzer(evidence_id, relation, analyzer_id, source_refs~).replace(
    old="claim-src",
    new="claim-adm",
  )
}

///|
/// The status of one obligation row of a plan.
fn adm_row(plan : String, proposition : String) -> String raise {
  let json = @dataset.parse_json(plan)
  for row in @frame.json_array_field(json, "obligations") {
    if @frame.json_string_field(row, "proposition") == Some(proposition) {
      match @frame.json_string_field(row, "status") {
        Some(status) => return status
        None => ()
      }
    }
  }
  fail("no row for " + proposition + " in " + plan)
}

///|
test "admission: a current proof discharges and supports" {
  let db = mi_setup("adm-current")
  let first = mi_candidate(db, "first")
  let (status, plan) = ledger_status([
    "obligations", "--db", db, "--id", first, "--kind", "remove_repeated_condition",
  ])
  assert_eq(status, 0, msg=plan)
  assert_eq(adm_row(plan, "predicate_equivalence"), "proven")
  let proof = adm_record(db, first, "predicate_equivalence", "proven")
  let ledger = adm_ledger(db, first, "adm-current")
  let (recorded, message) = src_record(
    db,
    ledger,
    "adm-current-supports.json",
    adm_fact("ev-current", "supports", proof),
  )
  assert_eq(recorded, 0, msg=message)
}

///|
test "admission: withdrawn models stay readable and are never decisive" {
  for version in ["semantic-local/2", "semantic-local/3"] {
    let db = mi_setup("adm-withdrawn-" + version.replace_all(old="/", new="-"))
    let first = mi_candidate(db, "first")
    let empty = mi_candidate(db, "empty_domain")
    adm_rekey(db, version)
    // Historical records remain structurally valid.
    let (valid, valid_message) = ledger_status(["validate", "--db", db])
    assert_eq(valid, 0, msg=valid_message)
    // The planner does not admit the withdrawn proof.
    let (status, plan) = ledger_status([
      "obligations", "--db", db, "--id", first, "--kind", "remove_repeated_condition",
    ])
    assert_eq(status, 0, msg=plan)
    assert_eq(adm_row(plan, "predicate_equivalence"), "unknown")
    assert_true(plan.contains("legacy_"), msg=plan)
    // Nor a withdrawn refutation.
    let (_, refuted_plan) = ledger_status([
      "obligations", "--db", db, "--id", empty, "--kind", "remove_repeated_condition",
    ])
    assert_eq(adm_row(refuted_plan, "predicate_equivalence"), "unknown")
    let proof = adm_record(db, first, "predicate_equivalence", "proven")
    let refutation = adm_record(db, empty, "predicate_equivalence", "refuted")
    let unknown = adm_record(db, first, "path_implies_condition", "unknown")
    let structural = adm_record(db, first, "same_condition_text", "proven")
    let ledger = adm_ledger(db, first, "adm-withdrawn")
    let before = ledger_digest_of_tree(ledger)
    // Supports with a withdrawn proof is refused and changes nothing.
    let (supported, support_message) = src_record(
      db,
      ledger,
      "adm-withdrawn-supports.json",
      adm_fact("ev-withdrawn", "supports", proof),
    )
    assert_true(supported != 0)
    assert_true(
      support_message.contains("historical_observation"),
      msg=support_message,
    )
    assert_eq(ledger_digest_of_tree(ledger), before)
    // The withdrawn refutation cannot contradict a claim of its candidate.
    let claim = ledger_write(
      "adm-empty-claim.json",
      ledger_claim_at(
        "claim-empty", empty, "src/models/models.mbt", 28, 1, 38, 2,
      ),
    )
    let (claimed, claim_message) = ledger_status([
      "ledger", "claim", "--db", db, "--ledger", ledger, "--input", claim,
    ])
    assert_eq(claimed, 0, msg=claim_message)
    let after_claim = ledger_digest_of_tree(ledger)
    let (contradicted, contradict_message) = src_record(
      db,
      ledger,
      "adm-withdrawn-contradicts.json",
      adm_fact(
        "ev-withdrawn-refuted",
        "contradicts",
        refutation,
        source_refs="{\"file\": \"src/models/models.mbt\", \"start\": [28, 1], \"end\": [38, 2]}",
      ).replace(old="claim-adm", new="claim-empty"),
    )
    assert_true(contradicted != 0)
    assert_true(
      contradict_message.contains("not admissible"),
      msg=contradict_message,
    )
    assert_eq(ledger_digest_of_tree(ledger), after_claim)
    // Inconclusive keeps the historical record as it is.
    let (kept, kept_message) = src_record(
      db,
      ledger,
      "adm-withdrawn-inconclusive.json",
      adm_fact("ev-withdrawn-inconclusive", "inconclusive", proof),
    )
    assert_eq(kept, 0, msg=kept_message)
    let (unknown_kept, unknown_message) = src_record(
      db,
      ledger,
      "adm-withdrawn-unknown.json",
      adm_fact("ev-withdrawn-unknown", "inconclusive", unknown),
    )
    assert_eq(unknown_kept, 0, msg=unknown_message)
    // A structural observation keeps its own judgment in an old dataset.
    let (structural_ok, structural_message) = src_record(
      db,
      ledger,
      "adm-withdrawn-structural.json",
      adm_fact("ev-structural", "supports", structural),
    )
    assert_eq(structural_ok, 0, msg=structural_message)
    let (validated, validation) = ledger_status([
      "ledger", "validate", "--db", db, "--ledger", ledger,
    ])
    assert_eq(validated, 0, msg=validation)
    // A history that already cites the withdrawn proof as support (forged
    // here, re-sealed so the chain itself checks) is reported, not rewritten.
    let seq = adm_event_seq(ledger, "ev-withdrawn-inconclusive")
    src_reseal_chain(ledger, seq, payload => {
      guard payload is Json::Object(map) else { return payload }
      let copy = Map::from_array(map.to_array())
      copy["relation"] = Json::string("supports")
      Json::object(copy)
    })
    let forged = ledger_digest_of_tree(ledger)
    let (reported, report) = ledger_status([
      "ledger", "validate", "--db", db, "--ledger", ledger,
    ])
    assert_true(reported != 0, msg=report)
    assert_true(report.contains("ev-withdrawn-inconclusive"), msg=report)
    assert_true(report.contains("not admissible"), msg=report)
    assert_eq(ledger_digest_of_tree(ledger), forged)
  }
}

///|
/// The sequence number of the event whose payload names `evidence_id`.
fn adm_event_seq(ledger : String, evidence_id : String) -> Int32 raise {
  let mut n = 1
  while @fs.path_exists(ledger + "/" + @ledger.event_path(n)) {
    let event = @dataset.parse_json(
      @fs.read_file_to_string(ledger + "/" + @ledger.event_path(n)),
    )
    match @frame.json_field(event, "payload") {
      Some(payload) =>
        if @frame.json_string_field(payload, "evidence_id") == Some(evidence_id) {
          return n
        }
      None => ()
    }
    n += 1
  }
  fail("no event records " + evidence_id)
}
