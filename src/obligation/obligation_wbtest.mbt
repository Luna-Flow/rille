// The obligation table and the status algebra. A proposition is proven only by
// a record that states that proposition and establishes it; a proposition no
// record states is `missing`, never `unknown`; and no aggregate of a plan
// certifies a transformation.

///|
fn ob_record(
  id : String,
  proposition : String,
  judgment : String,
  necessary : Bool,
  model : String?,
) -> @dataset.CandidateEvidence {
  @dataset.CandidateEvidence::new(
    id~,
    proposition~,
    judgment~,
    necessary~,
    verification_method="test",
    detail="a test record",
    model_id=model,
  )
}

///|
fn ob_candidate(rule : String) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string("cand-0000")
  m["rule"] = Json::string(rule)
  m["summary"] = Json::string("a summary")
  Json::object(m)
}

///|
fn ob_plan(
  kind : RewriteKind,
  records : Array[@dataset.CandidateEvidence],
) -> Json raise ObligationError {
  plan(
    kind~,
    candidate=ob_candidate(kind.rules()[0]),
    records~,
    dataset="dataset-x",
  )
}

///|
/// The message a refused plan gives, or "no error".
fn ob_error(kind : RewriteKind, rule : String) -> String {
  let document = plan(
    kind~,
    candidate=ob_candidate(rule),
    records=[],
    dataset="dataset-x",
  ) catch {
    e => return "\{e}"
  }
  ignore(document)
  "no error"
}

///|
/// Every obligation of a kind, each established by one record.
fn ob_all_proven(kind : RewriteKind) -> Array[@dataset.CandidateEvidence] {
  kind
  .obligations()
  .map(obligation => {
    ob_record(
      "ev-" + obligation.proposition(),
      obligation.proposition(),
      "proven",
      false,
      Some("model-x"),
    )
  })
}

///|
/// The compact text of a plan, or the message that refused it.
fn ob_text(
  kind : RewriteKind,
  records : Array[@dataset.CandidateEvidence],
) -> String {
  let document = ob_plan(kind, records) catch { e => return "refused: \{e}" }
  document.stringify()
}

///|
// oracle: A
test "the obligation table is static and names computed propositions" {
  assert_eq(rewrite_kinds().length(), 7)
  assert_true(
    RewriteKind::parse("remove_repeated_condition")
    is Some(RemoveRepeatedCondition),
  )
  // The three working-tree names published earlier stay accepted as aliases of
  // the canonical kind, and never replace its name.
  assert_true(
    RewriteKind::alias_of("merge_repeated_condition")
    is Some(RemoveRepeatedCondition),
  )
  assert_true(RewriteKind::parse("rename_variable") is None)
  for kind in rewrite_kinds() {
    assert_true(kind.rules().length() >= 1)
    assert_true(kind.obligations().length() > 0)
    assert_false(kind.intent() == "")
    // No row is planned twice, and every row says what it needs.
    let seen : Map[String, Unit] = Map([])
    for obligation in kind.obligations() {
      assert_false(seen.contains(obligation.key()))
      seen[obligation.key()] = ()
      assert_false(obligation.requires() == "")
      assert_false(obligation.oracle() == "")
    }
  }
  // Only the global predicate obligation has an analyzer proposition today;
  // the rest of the table is still required and names its own oracle.
  let repeated = RemoveRepeatedCondition
    .obligations()
    .map(obligation => obligation.key())
  assert_true(repeated.contains("predicate_equivalence"))
  assert_true(repeated.contains("path_execution_preserved"))
  let branches = MergeBranches.obligations().map(obligation => obligation.key())
  assert_true(branches.contains("branch_path_relation"))
}

///|
// oracle: A
test "a rule maps to the kinds that apply and a metric to none" {
  let names = RewriteKind::for_rule("structural/repeated_condition_text").map(kind => {
    kind.name()
  })
  let expected = [
    "remove_repeated_condition", "hoist_condition", "cache_value", "remove_unreachable_branch",
  ]
  assert_true(names == expected)
  let loops = RewriteKind::for_rule("structural/similar_loop_shape").map(kind => {
    kind.name()
  })
  assert_true(loops == ["extract_function", "fuse_loops"])
  // Deep nesting names a rewrite only when one exact condition site is chosen.
  let nesting = RewriteKind::for_rule("structural/deep_nesting").map(kind => {
    kind.name()
  })
  assert_true(nesting == ["remove_unreachable_branch"])
  // Decision density is a metric and names no rewrite.
  assert_true(
    RewriteKind::for_rule("structural/decision_density").length() == 0,
  )
}

///|
/// The status one proposition has under the admission rules, for a test that
/// asks about a proposition rather than a whole table row.
fn status_of(
  proposition : String,
  records : Array[@dataset.CandidateEvidence],
) -> ObligationStatus {
  let obligation = row(
    proposition,
    proposition,
    AllSites,
    "a test obligation",
    "a test oracle",
  )
  let (status, _) = discharge(obligation, records, None, false)
  status
}

///|
// oracle: B
test "an obligation is only proven by a record that states it" {
  // A proof needs a model: without one the record is a syntactic observation.
  let records = [
    ob_record("ev-1", "same_condition_text", "proven", false, Some("model-x")),
  ]
  assert_true(status_of("same_condition_text", records) == Proven)
  let modelless = [
    ob_record("ev-1", "same_condition_text", "proven", false, None),
  ]
  assert_true(status_of("same_condition_text", modelless) == Unknown)
  // A record about another proposition never stands in for this one.
  assert_true(status_of("value_stability_interval", records) == Missing)
  let unknown = [
    ob_record("ev-2", "value_stability_interval", "unknown", false, None),
  ]
  assert_true(status_of("value_stability_interval", unknown) == Unknown)
  // A refutation outranks a proof, whichever order the records arrive in.
  let both = [
    ob_record("ev-3", "predicate_equivalence", "proven", false, Some("m")),
    ob_record("ev-4", "predicate_equivalence", "refuted", false, None),
  ]
  assert_true(status_of("predicate_equivalence", both) == Refuted)
  assert_true(status_of("predicate_equivalence", both.rev()) == Refuted)
  // A different statement does not defeat a proof: only a refutation or the
  // absence of a model does.
  let mixed = [
    ob_record("ev-5", "predicate_equivalence", "proven", false, Some("m")),
    ob_record("ev-6", "predicate_equivalence", "unknown", false, None),
  ]
  assert_true(status_of("predicate_equivalence", mixed) == Proven)
}

///|
// oracle: A
test "a plan never certifies a rewrite, even with every available obligation proven" {
  // Only `predicate_equivalence` has an analyzer proposition, so a
  // repeated-condition plan cannot reach `obligations_met`: the other four rows
  // stay `missing` until an independent oracle establishes them.
  let records = ob_all_proven(RemoveRepeatedCondition)
  let text = ob_text(RemoveRepeatedCondition, records)
  assert_true(text.contains("\"status\":\"incomplete\""))
  assert_true(text.contains("\"proven\":1"))
  assert_true(text.contains("\"missing\":4"))
  assert_true(!text.contains("\"status\":\"obligations_met\""))
  // The one thing a plan may never say.
  assert_true(text.contains("\"certifies_transformation\":false"))
  assert_true(
    text.contains("\"transformation_correctness\":{\"judgment\":\"unknown\""),
  )
  assert_true(text.contains("it never certifies a transformation"))
}

///|
// oracle: B
test "an obligation the dataset never asked about is missing, not unknown" {
  let records = [
    ob_record("ev-1", "predicate_equivalence", "proven", false, Some("m")),
  ]
  let text = ob_text(RemoveRepeatedCondition, records)
  assert_true(text.contains("\"status\":\"incomplete\""))
  assert_true(text.contains("\"proven\":1"))
  assert_true(text.contains("\"missing\":4"))
  assert_true(text.contains("\"unknown\":0"))
  assert_true(text.contains("\"status\":\"missing\""))
  // The next action names the first open row and the oracle it needs.
  assert_true(text.contains("obtain the oracle for path_execution_preserved"))
  assert_true(text.contains("differential test over both paths"))
}

///|
// oracle: B
test "a refuted obligation blocks the plan and the next action says so" {
  let records = [
    ob_record("ev-1", "predicate_equivalence", "refuted", false, None),
  ]
  let text = ob_text(RemoveRepeatedCondition, records)
  assert_true(text.contains("\"status\":\"blocked\""))
  assert_true(text.contains("\"refuted\":1"))
  assert_true(text.contains("do not propose it"))
}

///|
// oracle: A
test "a rewrite kind is refused for a rule it does not apply to" {
  let shape = ob_error(
    RemoveRepeatedCondition,
    "structural/similar_branch_shape",
  )
  assert_true(
    shape.contains("does not apply to rule structural/similar_branch_shape"),
  )
  assert_true(shape.contains("merge_branches"))
  assert_true(shape.contains("extract_function"))
  // A metric rule names no rewrite at all, and says so.
  let metric = ob_error(RemoveRepeatedCondition, "structural/decision_density")
  assert_true(metric.contains("is a metric and names no rewrite"))
}

///|
// oracle: B
test "a necessary record the table does not plan is surfaced" {
  let records = [
    ob_record("ev-1", "behavior_equivalence", "unknown", true, None),
  ]
  let text = ob_text(RemoveRepeatedCondition, records)
  assert_true(text.contains("\"necessary_not_planned\":{\"count\":1"))
  assert_true(text.contains("\"proposition\":\"behavior_equivalence\""))
  assert_true(
    !text.contains(
      "\"obligation\":\"merge_repeated_condition.behavior_equivalence\"",
    ),
  )
  // An observation the producer did not mark necessary is not an obligation.
  let observed = [
    ob_record("ev-2", "behavior_equivalence", "unknown", false, None),
  ]
  let observed_text = ob_text(RemoveRepeatedCondition, observed)
  assert_true(observed_text.contains("\"necessary_not_planned\":{\"count\":0"))
}

///|
// oracle: A
test "a shared model id is written once and referenced by index" {
  let records = [
    ob_record("ev-1", "predicate_equivalence", "proven", false, Some("model-x")),
    ob_record("ev-2", "predicate_equivalence", "proven", false, Some("model-x")),
  ]
  let text = ob_text(RemoveRepeatedCondition, records)
  assert_true(text.contains("\"models\":[\"model-x\"]"))
  assert_true(text.contains("\"model\":0"))
  // One occurrence of the id in the whole document, not one per row.
  assert_eq(text.split("model-x").collect().length(), 2)
}

///|
// oracle: A
test "the byte budget covers the printed document and one newline" {
  let document = ob_plan(RemoveRepeatedCondition, []) catch {
    e => fail("\{e}")
  }
  let printed = document.stringify()
  let exact = @dataset.utf8_length(printed) + 1
  let fits = check_budget(document, Some(exact)) catch { e => fail("\{e}") }
  assert_eq(fits.stringify(), printed)
  let refused = try {
    let checked = check_budget(document, Some(exact - 1))
    ignore(checked)
    false
  } catch {
    BudgetTooSmall(..) => true
    _ => false
  }
  assert_true(refused)
  // No budget means no check at all.
  let unbudgeted = check_budget(document, None) catch { e => fail("\{e}") }
  assert_eq(unbudgeted.stringify(), printed)
}

///|
// oracle: B
test "a legacy path-qualified predicate record cannot discharge the global obligation" {
  let records = [
    ob_record("ev-1", "predicate_equivalence", "proven", false, Some("m")),
  ]
  // Under the current model the one available obligation is established.
  assert_true(
    ob_text(RemoveRepeatedCondition, records).contains("\"proven\":1"),
  )
  // ...but a dataset produced by semantic-local/2 decided predicate
  // equivalence on the sites' paths, so its record is not a global proof and
  // the plan cannot complete.
  let document = plan(
    kind=RemoveRepeatedCondition,
    candidate=ob_candidate("structural/repeated_condition_text"),
    records~,
    dataset="dataset-x",
    semantic_version="semantic-local/2",
  ) catch {
    e => fail("\{e}")
  }
  let text = document.stringify()
  assert_true(text.contains("legacy_path_qualified_semantics"))
  assert_true(text.contains("\"status\":\"incomplete\""))
  assert_true(!text.contains("\"status\":\"obligations_met\""))
  assert_true(text.contains("\"certifies_transformation\":false"))
}
