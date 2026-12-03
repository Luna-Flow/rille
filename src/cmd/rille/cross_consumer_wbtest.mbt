// One evidence artifact, four consumers. A re-sealed artifact (digests and
// dataset id recomputed) that the validated reader refuses is refused by every
// consumer — `validate`, `obligations`, a ledger analyzer fact and the compact
// shortlist with evidence — and a well-formed record that semantic admission
// does not admit is readable everywhere but decisive nowhere.

///|
/// Rewrites the whole record list of `candidate`, then re-seals it.
fn cc_rewrite(
  db : String,
  candidate : String,
  change : (Array[Json]) -> Array[Json] raise,
) -> Unit raise {
  let records = change(mi_records(db, candidate))
  src_reseal(
    db,
    src_evidence_path(candidate),
    records.map(record => record.stringify()),
  )
}

///|
/// The id of the predicate_equivalence record of `candidate`.
fn cc_predicate_id(db : String, candidate : String) -> String raise {
  for record in mi_records(db, candidate) {
    if mi_proposition("predicate_equivalence")(record) {
      return @frame.json_string_field(record, "id").unwrap()
    }
  }
  fail("no predicate_equivalence record")
}

///|
/// A one-record edit of the predicate_equivalence record.
fn cc_edit(
  edit : (Map[String, Json]) -> Unit raise,
) -> (Array[Json]) -> Array[Json] raise {
  records => {
    for record in records {
      if mi_proposition("predicate_equivalence")(record) {
        guard record is Json::Object(map) else { fail("a record is no object") }
        edit(map)
      }
    }
    records
  }
}

///|
/// The model id with `change` applied.
fn cc_model_id(
  change : (String) -> String raise,
) -> (Map[String, Json]) -> Unit raise {
  record => {
    let model = mi_model(record)
    guard model.get("id") is Some(Json::String(id)) else { fail("no id") }
    model["id"] = Json::string(change(id))
  }
}

///|
test "cross-consumer: structurally corrupt evidence is refused by every consumer" {
  let cases : Array[
    (String, (String, String) -> (Array[Json]) -> Array[Json] raise),
  ] = [
    (
      "cc-owner",
      (_, second) => {
        cc_edit(record => record["candidate"] = Json::string(second))
      },
    ),
    (
      "cc-missing",
      (_, _) => {
        records => {
          records.filter(r => !mi_proposition("same_condition_text")(r))
        }
      },
    ),
    (
      "cc-duplicate",
      (_, _) => {
        records => {
          let out = records.copy()
          out.push(records[0])
          out
        }
      },
    ),
    (
      "cc-judgment",
      (_, _) => cc_edit(record => record["judgment"] = { "judgment": "proven" }),
    ),
    (
      "cc-subject",
      (_, _) => {
        cc_edit(record => {
          guard record.get("subject") is Some(Json::Object(subject)) else {
            fail("no subject")
          }
          subject["schema"] = Json::string("rille.evidence-subject/0")
        })
      },
    ),
    (
      "cc-scope",
      (_, _) => {
        cc_edit(record => {
          guard record.get("subject") is Some(Json::Object(subject)) else {
            fail("no subject")
          }
          subject["scope"] = Json::string("exact_site")
        })
      },
    ),
    ("cc-declaration", (foreign, _) => cc_edit(cc_model_id(_ => foreign))),
    (
      "cc-truncated",
      (_, _) => {
        cc_edit(
          cc_model_id(id => id.clamped_view(end=id.length() - 2).to_owned()),
        )
      },
    ),
    ("cc-trailing", (_, _) => cc_edit(cc_model_id(id => id + "0:"))),
    (
      "cc-assumptions",
      (_, _) => {
        cc_edit(record => {
          record["assumptions"] = Json::array([Json::string("another")])
        })
      },
    ),
  ]
  for case in cases {
    let (name, make) = case
    let db = mi_setup(name)
    let first = mi_candidate(db, "first")
    let second = mi_candidate(db, "second")
    let foreign = mi_model_id(db, second, "predicate_equivalence")
    let cited = cc_predicate_id(db, first)
    cc_rewrite(db, first, make(foreign, second))
    let (valid, valid_message) = ledger_status(["validate", "--db", db])
    assert_true(valid != 0, msg="\{name}: validate accepted: " + valid_message)
    let (planned, plan) = ledger_status([
      "obligations", "--db", db, "--id", first, "--kind", "remove_repeated_condition",
    ])
    assert_true(planned != 0, msg="\{name}: obligations accepted: " + plan)
    let (listed, listing) = ledger_status([
      "findings", "--db", db, "--format", "compact", "--with-evidence",
    ])
    assert_true(listed != 0, msg="\{name}: findings accepted: " + listing)
    // A ledger bound to this dataset cannot cite the record either.
    let ledger = adm_ledger(db, first, name)
    let before = ledger_digest_of_tree(ledger)
    let (recorded, record_message) = src_record(
      db,
      ledger,
      name + "-fact.json",
      adm_fact("ev-" + name, "inconclusive", cited),
    )
    assert_true(
      recorded != 0,
      msg="\{name}: ledger accepted: " + record_message,
    )
    assert_eq(ledger_digest_of_tree(ledger), before)
  }
}

///|
/// The evidence summary of `candidate` in the compact shortlist.
fn cc_summary(db : String, candidate : String) -> Json raise {
  let (status, text) = ledger_status([
    "findings", "--db", db, "--format", "compact", "--with-evidence",
  ])
  assert_eq(status, 0, msg=text)
  let page = @dataset.parse_json(text)
  for item in @frame.json_array_field(page, "candidates") {
    if @frame.json_string_field(item, "id") == Some(candidate) {
      return @frame.json_field(item, "evidence_summary").unwrap()
    }
  }
  fail("no compact item for " + candidate)
}

///|
fn cc_count(summary : Json, group : String, key : String) -> Int32 {
  match @frame.json_field(summary, group) {
    Some(counts) =>
      match @frame.json_field(counts, key) {
        Some(Json::Number(n, ..)) => n.to_int()
        _ => -1
      }
    None => -1
  }
}

///|
fn cc_number(summary : Json, key : String) -> Int32 {
  match @frame.json_field(summary, key) {
    Some(Json::Number(n, ..)) => n.to_int()
    _ => -1
  }
}

///|
test "cross-consumer: the compact summary separates raw and effective judgments" {
  let db = mi_setup("cc-current")
  let first = mi_candidate(db, "first")
  let current = cc_summary(db, first)
  // The current proof counts as a current semantic proof.
  assert_true(cc_count(current, "effective_judgment_counts", "proven") > 0)
  assert_true(cc_number(current, "current_semantic_count") > 0)
  assert_eq(cc_number(current, "historical_observation_count"), 0)
  assert_true(cc_number(current, "structural_observation_count") > 0)
  let records = mi_records(db, first).length()
  let raw_total = cc_count(current, "raw_judgment_counts", "proven") +
    cc_count(current, "raw_judgment_counts", "refuted") +
    cc_count(current, "raw_judgment_counts", "unknown")
  assert_eq(raw_total, records)
  // Every excerpt says how it was interpreted.
  for excerpt in @frame.json_array_field(current, "propositions") {
    assert_true(@frame.json_string_field(excerpt, "admission") is Some(_))
    assert_true(
      @frame.json_string_field(excerpt, "effective_judgment") is Some(_),
    )
  }
}

///|
test "cross-consumer: withdrawn evidence is readable, historical and never a current proof" {
  let db = mi_setup("cc-withdrawn")
  let first = mi_candidate(db, "first")
  let current = cc_summary(db, first)
  adm_rekey(db, "semantic-local/2")
  let (valid, message) = ledger_status(["validate", "--db", db])
  assert_eq(valid, 0, msg=message)
  let summary = cc_summary(db, first)
  // The raw judgments are what they were; the Boolean ones are historical.
  assert_eq(
    @frame.json_field(summary, "raw_judgment_counts"),
    @frame.json_field(current, "raw_judgment_counts"),
  )
  assert_eq(cc_number(summary, "current_semantic_count"), 0)
  assert_true(cc_number(summary, "historical_observation_count") > 0)
  // Structural observations keep their own judgment.
  assert_eq(
    cc_number(summary, "structural_observation_count"),
    cc_number(current, "structural_observation_count"),
  )
  // No Boolean record is effectively proven or refuted any more: what stays
  // decided is structural only.
  let structural_proven = cc_count(
    summary, "effective_judgment_counts", "proven",
  )
  assert_true(
    structural_proven < cc_count(current, "effective_judgment_counts", "proven"),
  )
}

///|
test "cross-consumer: an invalid witness is readable but not a current refutation" {
  let db = mi_setup("cc-witness")
  let empty = mi_candidate(db, "empty_domain")
  let before = cc_summary(db, empty)
  mi_tamper(db, empty, mi_proposition("predicate_equivalence"), record => {
    guard record.get("judgment") is Some(Json::Object(judgment)) else {
      fail("no judgment")
    }
    judgment["counterexample"] = [{ "variable": "x#0", "value": true }]
  })
  let (valid, message) = ledger_status(["validate", "--db", db])
  assert_eq(valid, 0, msg=message)
  let after = cc_summary(db, empty)
  assert_eq(
    cc_count(after, "effective_judgment_counts", "refuted"),
    cc_count(before, "effective_judgment_counts", "refuted") - 1,
  )
  assert_eq(
    cc_number(after, "rejected_count"),
    cc_number(before, "rejected_count") + 1,
  )
  let (_, plan) = ledger_status([
    "obligations", "--db", db, "--id", empty, "--kind", "remove_repeated_condition",
  ])
  assert_eq(adm_row(plan, "predicate_equivalence"), "unknown")
}

///|
test "cross-consumer: a proof over a subject its proposition does not take is readable and never decisive" {
  let db = mi_setup("cc-scope-mismatch")
  let first = mi_candidate(db, "first")
  let before = cc_summary(db, first)
  let proof = adm_record(db, first, "predicate_equivalence", "proven")
  // The candidate has exactly two sites, so a pair of them is a well-formed
  // subject; a proof of equivalence over a pair is not a proof over all sites.
  mi_tamper(db, first, mi_proposition("predicate_equivalence"), record => {
    guard record.get("subject") is Some(Json::Object(subject)) else {
      fail("no subject")
    }
    subject["scope"] = Json::string("site_pair")
  })
  // Readable: the record is well formed.
  let (valid, message) = ledger_status(["validate", "--db", db])
  assert_eq(valid, 0, msg=message)
  // The planner does not discharge the row with it.
  let (planned, plan) = ledger_status([
    "obligations", "--db", db, "--id", first, "--kind", "remove_repeated_condition",
  ])
  assert_eq(planned, 0, msg=plan)
  assert_eq(adm_row(plan, "predicate_equivalence"), "unknown")
  // A ledger cannot cite it as support, and the refusal changes nothing.
  let ledger = adm_ledger(db, first, "cc-scope-mismatch")
  let unchanged = ledger_digest_of_tree(ledger)
  let (supported, support_message) = src_record(
    db,
    ledger,
    "cc-scope-mismatch-supports.json",
    adm_fact("ev-scope-mismatch", "supports", proof),
  )
  assert_true(supported != 0, msg=support_message)
  assert_true(
    support_message.contains("incompatible_proposition_subject"),
    msg=support_message,
  )
  assert_eq(ledger_digest_of_tree(ledger), unchanged)
  // The compact summary keeps the raw judgment and reports why it is unknown.
  let after = cc_summary(db, first)
  assert_eq(
    @frame.json_field(after, "raw_judgment_counts"),
    @frame.json_field(before, "raw_judgment_counts"),
  )
  assert_eq(
    cc_count(after, "effective_judgment_counts", "proven"),
    cc_count(before, "effective_judgment_counts", "proven") - 1,
  )
  assert_eq(
    cc_number(after, "rejected_count"),
    cc_number(before, "rejected_count") + 1,
  )
}

///|
test "cross-consumer: a refutation over a subject its proposition does not take is reported in the compact excerpts" {
  let db = mi_setup("cc-scope-mismatch-refuted")
  let empty = mi_candidate(db, "empty_domain")
  let refutation = adm_record(db, empty, "predicate_equivalence", "refuted")
  // Both sites of the candidate as all_sites: well formed, but a refutation
  // names the pair that differs, not a universal.
  mi_tamper(db, empty, mi_proposition("predicate_equivalence"), record => {
    guard record.get("subject") is Some(Json::Object(subject)) else {
      fail("no subject")
    }
    subject["scope"] = Json::string("all_sites")
  })
  let (valid, message) = ledger_status(["validate", "--db", db])
  assert_eq(valid, 0, msg=message)
  let (_, plan) = ledger_status([
    "obligations", "--db", db, "--id", empty, "--kind", "remove_repeated_condition",
  ])
  assert_eq(adm_row(plan, "predicate_equivalence"), "unknown")
  // It cannot contradict a claim of its candidate either.
  let ledger = adm_ledger(db, empty, "cc-scope-mismatch-refuted")
  let unchanged = ledger_digest_of_tree(ledger)
  let (contradicted, contradict_message) = src_record(
    db,
    ledger,
    "cc-scope-mismatch-contradicts.json",
    adm_fact(
      "ev-scope-mismatch-refuted",
      "contradicts",
      refutation,
      source_refs="{\"file\": \"src/models/models.mbt\", \"start\": [6, 1], \"end\": [14, 2]}",
    ),
  )
  assert_true(contradicted != 0, msg=contradict_message)
  assert_true(
    contradict_message.contains("incompatible_proposition_subject"),
    msg=contradict_message,
  )
  assert_eq(ledger_digest_of_tree(ledger), unchanged)
  let summary = cc_summary(db, empty)
  let excerpts = @frame.json_array_field(summary, "propositions").filter(e => {
    @frame.json_string_field(e, "proposition") == Some("predicate_equivalence")
  })
  assert_eq(excerpts.length(), 1, msg=summary.stringify())
  assert_eq(@frame.json_string_field(excerpts[0], "judgment"), Some("refuted"))
  assert_eq(
    @frame.json_string_field(excerpts[0], "effective_judgment"),
    Some("unknown"),
  )
  assert_eq(
    @frame.json_string_field(excerpts[0], "admission_reason"),
    Some("incompatible_proposition_subject"),
  )
}
