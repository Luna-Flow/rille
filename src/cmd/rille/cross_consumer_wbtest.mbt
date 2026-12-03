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
