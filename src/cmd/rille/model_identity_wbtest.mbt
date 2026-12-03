// Stored model identities at the command line. Each test re-seals one tampered
// evidence artifact (digest, bytes, record count and dataset id all check), so
// only the reader's own decoding of the model identity can refuse it.

///|
/// A fresh evidence dataset of `testdata/acceptance/models`: one candidate
/// each for `first`, `second` (the same Boolean domain, another declaration)
/// and `empty_domain` (no variables).
fn mi_setup(name : String) -> String raise {
  let root = "_build/model-tests/" + name
  test_remove_tree(root)
  let db = root + "/db"
  let (status, message) = ledger_status([
    "scan", "--module", "testdata/acceptance/models", "--profile", "evidence", "--out",
    db, "--format", "summary",
  ])
  if status != 0 {
    fail("cannot build the dataset: " + message)
  }
  db
}

///|
/// The candidate whose summary names `function`.
fn mi_candidate(db : String, function : String) -> String raise {
  let (_, output) = ledger_status([
    "findings", "--db", db, "--format", "compact",
  ])
  let page = @dataset.parse_json(output)
  for candidate in @frame.json_array_field(page, "candidates") {
    match
      (
        @frame.json_string_field(candidate, "summary"),
        @frame.json_string_field(candidate, "id"),
      ) {
      (Some(summary), Some(id)) if summary.has_suffix(" in " + function) =>
        return id
      _ => ()
    }
  }
  fail("no candidate for " + function)
}

///|
/// The stored records of one candidate, parsed.
fn mi_records(db : String, candidate : String) -> Array[Json] raise {
  src_evidence_lines(db, candidate).map(line => @dataset.parse_json(line))
}

///|
/// Rewrites every record of `candidate` that `select` picks with `edit`, then
/// re-seals the artifact and the dataset identity.
fn mi_tamper(
  db : String,
  candidate : String,
  select : (Json) -> Bool,
  edit : (Map[String, Json]) -> Unit raise,
) -> Unit raise {
  let lines : Array[String] = []
  let mut edited = 0
  for record in mi_records(db, candidate) {
    if select(record) {
      guard record is Json::Object(map) else { fail("a record is no object") }
      edit(map)
      edited += 1
    }
    lines.push(record.stringify())
  }
  if edited == 0 {
    fail("no record was selected")
  }
  src_reseal(db, src_evidence_path(candidate), lines)
}

///|
fn mi_proposition(name : String) -> (Json) -> Bool {
  record => @frame.json_string_field(record, "proposition") == Some(name)
}

///|
/// The model object of a record.
fn mi_model(record : Map[String, Json]) -> Map[String, Json] raise {
  guard record.get("model") is Some(Json::Object(model)) else {
    fail("the record has no model")
  }
  model
}

///|
/// The model id of the first record of `candidate` stating `proposition`.
fn mi_model_id(
  db : String,
  candidate : String,
  proposition : String,
) -> String raise {
  for record in mi_records(db, candidate) {
    if mi_proposition(proposition)(record) {
      match @frame.json_field(record, "model") {
        Some(model) =>
          match @frame.json_string_field(model, "id") {
            Some(id) => return id
            None => ()
          }
        None => ()
      }
    }
  }
  fail("no model for \{proposition}")
}

///|
/// Replaces the first `old` in `text`; the test fails when there is none.
fn mi_replace(text : String, old : String, new : String) -> String raise {
  match text.find(old) {
    Some(i) =>
      text.clamped_view(end=i).to_owned() +
      new +
      text.clamped_view(start=i + old.length()).to_owned()
    None => fail("no `\{old}` in the model id")
  }
}

///|
/// `validate` refuses the dataset and names `expected`.
fn mi_refused(db : String, expected : String) -> Unit raise {
  let (status, message) = ledger_status(["validate", "--db", db])
  assert_true(status != 0, msg="validate accepted: " + message)
  assert_true(message.contains(expected), msg=message)
}

///|
test "model identity: the fixture's own models validate" {
  let db = mi_setup("mi-clean")
  let (status, message) = ledger_status(["validate", "--db", db])
  assert_eq(status, 0, msg=message)
}

///|
test "model identity: a model of another declaration in the same snapshot is refused" {
  let db = mi_setup("mi-foreign-declaration")
  let first = mi_candidate(db, "first")
  let second = mi_candidate(db, "second")
  let foreign = mi_model_id(db, second, "predicate_equivalence")
  let own = mi_model_id(db, first, "predicate_equivalence")
  // Same snapshot, target, kind, assumptions and Boolean domain: only the
  // declaration differs.
  assert_true(foreign != own)
  mi_tamper(db, first, mi_proposition("predicate_equivalence"), record => {
    mi_model(record)["id"] = Json::string(foreign)
  })
  mi_refused(db, "the model belongs to another declaration")
}

///|
test "model identity: truncated, extended and non-canonical ids are refused" {
  for
    case in [
      (
        "mi-truncated",
        (id : String) => id.clamped_view(end=id.length() - 3).to_owned(),
      ),
      ("mi-trailing", (id : String) => id + "1:x"),
      (
        "mi-prefix-only",
        (id : String) => {
          // The four fields the old reader looked at, and nothing after them.
          let cut = id.find("25:immutable_bool_parameters").unwrap()
          id.clamped_view(end=cut).to_owned()
        },
      ),
    ] {
    let (name, change) = case
    let db = mi_setup(name)
    let first = mi_candidate(db, "first")
    mi_tamper(db, first, mi_proposition("predicate_equivalence"), record => {
      let model = mi_model(record)
      guard model.get("id") is Some(Json::String(id)) else { fail("no id") }
      model["id"] = Json::string(change(id))
    })
    mi_refused(db, "the model id is not a canonical model identity")
  }
}

///|
test "model identity: snapshot, target and semantic version must be the dataset's" {
  let replacements = [
    ("mi-target", "6:native", "2:js", "another snapshot or target"),
    (
      "mi-version", "16:semantic-local/4", "16:semantic-local/3", "semantic version",
    ),
  ]
  for case in replacements {
    let (name, old, new, expected) = case
    let db = mi_setup(name)
    let first = mi_candidate(db, "first")
    mi_tamper(db, first, mi_proposition("predicate_equivalence"), record => {
      let model = mi_model(record)
      guard model.get("id") is Some(Json::String(id)) else { fail("no id") }
      model["id"] = Json::string(mi_replace(id, old, new))
    })
    mi_refused(db, expected)
  }
  // Another snapshot id of the same length.
  let db = mi_setup("mi-snapshot")
  let first = mi_candidate(db, "first")
  mi_tamper(db, first, mi_proposition("predicate_equivalence"), record => {
    let model = mi_model(record)
    guard model.get("id") is Some(Json::String(id)) else { fail("no id") }
    model["id"] = Json::string(
      mi_replace(id, ":snapshot-", ":snapshot-0") |> mi_drop_after_snapshot,
    )
  })
  mi_refused(db, "another snapshot or target")
}

///|
/// Keeps the snapshot atom's byte length after one character was inserted
/// right after `snapshot-`: the last hex digit of the snapshot id goes.
fn mi_drop_after_snapshot(id : String) -> String {
  let start = id.find(":snapshot-0").unwrap() + 1
  // `snapshot-` plus 64 hex digits, now 66 characters long.
  id.clamped_view(end=start + 65).to_owned() +
  id.clamped_view(start=start + 66).to_owned()
}

///|
test "model identity: metadata that disagrees with the identity is refused" {
  let edits : Array[(String, (Map[String, Json]) -> Unit raise, String)] = [
    (
      "mi-record-assumptions",
      record => record["assumptions"] = Json::array([Json::string("another")]),
      "assumptions disagree",
    ),
    (
      "mi-model-assumptions",
      record => mi_model(record)["assumptions"] = Json::array([]),
      "assumptions disagree",
    ),
    (
      "mi-domain",
      record => {
        mi_model(record)["domain"] = Json::array([Json::string("other#0")])
      },
      "domain disagrees",
    ),
    (
      "mi-kind",
      record => mi_model(record)["kind"] = Json::string("another_kind"),
      "kind disagrees",
    ),
  ]
  for case in edits {
    let (name, edit, expected) = case
    let db = mi_setup(name)
    let first = mi_candidate(db, "first")
    mi_tamper(db, first, mi_proposition("predicate_equivalence"), edit)
    mi_refused(db, expected)
  }
}

///|
test "model identity: an abstract model reads as an identity but is never program evidence" {
  let db = mi_setup("mi-abstract")
  let first = mi_candidate(db, "first")
  let own = mi_model_id(db, first, "predicate_equivalence")
  guard @reason.ModelIdentity::parse(own) is Some(identity) else {
    fail("the fixture's own model does not decode")
  }
  let abstract_ : @reason.ModelIdentity = Abstract(
    namespace_name="test",
    kind=identity.kind(),
    max_variables=identity.max_variables(),
    evaluation_budget=identity.evaluation_budget(),
    assumptions=identity.assumptions(),
    binding_domain=identity.binding_domain(),
  )
  mi_tamper(db, first, mi_proposition("predicate_equivalence"), record => {
    mi_model(record)["id"] = Json::string(abstract_.text())
  })
  let (status, message) = ledger_status(["validate", "--db", db])
  assert_eq(status, 0, msg=message)
  let (planned, plan) = ledger_status([
    "obligations", "--db", db, "--id", first, "--kind", "remove_repeated_condition",
  ])
  assert_eq(planned, 0, msg=plan)
  assert_true(plan.contains("abstract_model"), msg=plan)
  assert_false(plan.contains("\"status\":\"obligations_met\""))
}
