// A Boolean model with no variables has exactly one valuation, the empty one,
// so an empty counterexample can be a complete witness. What is checked is the
// witness's shape against the model's domain, not that it refutes a formula.

///|
test "witness: an empty-domain refutation blocks the plan" {
  let db = mi_setup("wit-empty-domain")
  let empty = mi_candidate(db, "empty_domain")
  // The stored record: refuted, an empty witness, an empty domain.
  let mut found = false
  for record in mi_records(db, empty) {
    if mi_proposition("predicate_equivalence")(record) {
      let judgment = @frame.json_field(record, "judgment").unwrap()
      assert_eq(@frame.json_string_field(judgment, "judgment"), Some("refuted"))
      assert_eq(@frame.json_field(judgment, "counterexample"), Some([]))
      let model = @frame.json_field(record, "model").unwrap()
      assert_eq(@frame.json_field(model, "domain"), Some([]))
      found = true
    }
  }
  assert_true(found)
  let (status, plan) = ledger_status([
    "obligations", "--db", db, "--id", empty, "--kind", "remove_repeated_condition",
  ])
  assert_eq(status, 0, msg=plan)
  assert_eq(adm_row(plan, "predicate_equivalence"), "refuted")
  assert_true(plan.contains("\"status\":\"blocked\""), msg=plan)
  assert_true(
    plan.contains("\"transformation_correctness\":{\"judgment\":\"unknown\""),
    msg=plan,
  )
}

///|
test "witness: an absent, null or foreign witness leaves the row unknown" {
  let edits : Array[(String, (Map[String, Json]) -> Unit raise)] = [
    (
      "wit-absent",
      record => {
        guard record.get("judgment") is Some(Json::Object(judgment)) else {
          fail("no judgment")
        }
        judgment.remove("counterexample")
      },
    ),
    (
      "wit-null",
      record => {
        guard record.get("judgment") is Some(Json::Object(judgment)) else {
          fail("no judgment")
        }
        judgment["counterexample"] = Json::null()
      },
    ),
    (
      "wit-foreign",
      record => {
        guard record.get("judgment") is Some(Json::Object(judgment)) else {
          fail("no judgment")
        }
        judgment["counterexample"] = [{ "variable": "x#0", "value": true }]
      },
    ),
  ]
  for case in edits {
    let (name, edit) = case
    let db = mi_setup(name)
    let empty = mi_candidate(db, "empty_domain")
    mi_tamper(db, empty, mi_proposition("predicate_equivalence"), edit)
    let (valid, message) = ledger_status(["validate", "--db", db])
    assert_eq(valid, 0, msg=message)
    let (status, plan) = ledger_status([
      "obligations", "--db", db, "--id", empty, "--kind", "remove_repeated_condition",
    ])
    assert_eq(status, 0, msg=plan)
    assert_eq(adm_row(plan, "predicate_equivalence"), "unknown", msg=name)
    assert_true(plan.contains("invalid_witness"), msg=plan)
    assert_false(plan.contains("\"status\":\"blocked\""))
  }
}

///|
test "witness: a non-Boolean witness value is a malformed record" {
  let db = mi_setup("wit-non-boolean")
  let empty = mi_candidate(db, "empty_domain")
  mi_tamper(db, empty, mi_proposition("predicate_equivalence"), record => {
    guard record.get("judgment") is Some(Json::Object(judgment)) else {
      fail("no judgment")
    }
    judgment["counterexample"] = [{ "variable": "x#0", "value": "true" }]
  })
  mi_refused(db, "a counterexample value is not a boolean")
}
