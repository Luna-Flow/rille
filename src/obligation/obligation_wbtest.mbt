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
      None,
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
  assert_eq(rewrite_kinds().length(), 3)
  assert_true(
    RewriteKind::parse("merge_repeated_condition")
    is Some(MergeRepeatedCondition),
  )
  assert_true(RewriteKind::parse("rename_variable") is None)
  for kind in rewrite_kinds() {
    assert_eq(kind.rules().length(), 1)
    assert_true(kind.obligations().length() > 0)
    assert_false(kind.intent() == "")
    // No proposition is planned twice, and every row says why it is needed.
    let seen : Map[String, Unit] = Map([])
    for obligation in kind.obligations() {
      assert_false(seen.contains(obligation.proposition()))
      seen[obligation.proposition()] = ()
      assert_false(obligation.requires() == "")
    }
  }
  // The design document calls same_runtime_value and predicate_equivalence the
  // necessary obligations of the repeated-condition rule; a plan that dropped
  // them would be weaker than the finding it plans.
  let repeated = MergeRepeatedCondition
    .obligations()
    .map(obligation => obligation.proposition())
  assert_true(repeated.contains("same_runtime_value"))
  assert_true(repeated.contains("predicate_equivalence"))
  // A shape rule is a metric, and its plan still names the one proposition
  // that can never be established.
  let branches = MergeSimilarBranches
    .obligations()
    .map(obligation => obligation.proposition())
  assert_true(branches.contains("behavior_equivalence"))
}

///|
// oracle: A
test "a rule maps to the kinds that apply and a metric to none" {
  let names = RewriteKind::for_rule("structural/repeated_condition_text").map(kind => {
    kind.name()
  })
  assert_true(names == ["merge_repeated_condition"])
  let loops = RewriteKind::for_rule("structural/similar_loop_shape").map(kind => {
    kind.name()
  })
  assert_true(loops == ["merge_similar_loops"])
  assert_true(RewriteKind::for_rule("structural/deep_nesting").length() == 0)
  assert_true(
    RewriteKind::for_rule("structural/decision_density").length() == 0,
  )
}

///|
// oracle: B
test "an obligation is only proven by a record that states it" {
  let records = [
    ob_record("ev-1", "same_condition_text", "proven", false, None),
  ]
  assert_true(status_of("same_condition_text", records) == Proven)
  // A record about another proposition never stands in for this one.
  assert_true(status_of("value_stability", records) == Missing)
  let unknown = [ob_record("ev-2", "value_stability", "unknown", false, None)]
  assert_true(status_of("value_stability", unknown) == Unknown)
  // A refutation outranks a proof, whichever order the records arrive in.
  let both = [
    ob_record("ev-3", "same_runtime_value", "proven", false, None),
    ob_record("ev-4", "same_runtime_value", "refuted", false, None),
  ]
  assert_true(status_of("same_runtime_value", both) == Refuted)
  assert_true(status_of("same_runtime_value", both.rev()) == Refuted)
  // Records that disagree never add up to a proof.
  let mixed = [
    ob_record("ev-5", "same_runtime_value", "proven", false, None),
    ob_record("ev-6", "same_runtime_value", "unknown", false, None),
  ]
  assert_true(status_of("same_runtime_value", mixed) == Unknown)
}

///|
// oracle: A
test "a plan with every obligation proven still certifies nothing" {
  let text = ob_text(
    MergeRepeatedCondition,
    ob_all_proven(MergeRepeatedCondition),
  )
  assert_true(text.contains("\"status\":\"obligations_met\""))
  assert_true(
    text.contains(
      "\"counts\":{\"total\":6,\"proven\":6,\"refuted\":0,\"unknown\":0,\"missing\":0}",
    ),
  )
  // The one thing a plan may never say.
  assert_true(text.contains("\"certifies_transformation\":false"))
  assert_true(
    text.contains("\"transformation_correctness\":{\"judgment\":\"unknown\""),
  )
  assert_true(text.contains("does not certify the rewrite"))
}

///|
// oracle: B
test "an obligation the dataset never asked about is missing, not unknown" {
  let records = [
    ob_record("ev-1", "same_condition_text", "proven", false, None),
  ]
  let text = ob_text(MergeRepeatedCondition, records)
  assert_true(text.contains("\"status\":\"incomplete\""))
  assert_true(text.contains("\"proven\":1"))
  assert_true(text.contains("\"missing\":5"))
  assert_true(text.contains("\"unknown\":0"))
  assert_true(text.contains("\"status\":\"missing\""))
  // The next action names the first unproven obligation in table order.
  assert_true(
    text.contains("record evidence that establishes same_lexical_bindings"),
  )
}

///|
// oracle: B
test "a refuted obligation blocks the plan and the next action says so" {
  let records = [
    ob_record("ev-1", "same_reaching_definition", "refuted", false, None),
  ]
  let text = ob_text(MergeRepeatedCondition, records)
  assert_true(text.contains("\"status\":\"blocked\""))
  assert_true(text.contains("\"refuted\":1"))
  assert_true(text.contains("do not propose the rewrite"))
}

///|
// oracle: A
test "a rewrite kind is refused for a rule it does not apply to" {
  let shape = ob_error(
    MergeRepeatedCondition,
    "structural/similar_branch_shape",
  )
  assert_true(
    shape.contains("does not apply to rule structural/similar_branch_shape"),
  )
  assert_true(shape.contains("merge_similar_branches"))
  // A metric rule names no rewrite at all, and says so.
  let metric = ob_error(MergeRepeatedCondition, "structural/deep_nesting")
  assert_true(metric.contains("is a metric and names no rewrite"))
}

///|
// oracle: B
test "a necessary record the table does not plan is surfaced" {
  let records = [
    ob_record("ev-1", "behavior_equivalence", "unknown", true, None),
  ]
  let text = ob_text(MergeRepeatedCondition, records)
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
  let observed_text = ob_text(MergeRepeatedCondition, observed)
  assert_true(observed_text.contains("\"necessary_not_planned\":{\"count\":0"))
}

///|
// oracle: A
test "a shared model id is written once and referenced by index" {
  let records = [
    ob_record("ev-1", "same_condition_text", "proven", false, Some("model-x")),
    ob_record("ev-2", "same_lexical_bindings", "proven", false, Some("model-x")),
  ]
  let text = ob_text(MergeRepeatedCondition, records)
  assert_true(text.contains("\"models\":[\"model-x\"]"))
  assert_true(text.contains("\"model\":0"))
  // One occurrence of the id in the whole document, not one per row.
  assert_eq(text.split("model-x").collect().length(), 2)
}

///|
// oracle: A
test "the byte budget covers the printed document and one newline" {
  let document = ob_plan(MergeRepeatedCondition, []) catch { e => fail("\{e}") }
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
  let records = ob_all_proven(MergeRepeatedCondition)
  // Under the current model the same records reach `obligations_met`...
  assert_true(
    ob_text(MergeRepeatedCondition, records).contains(
      "\"status\":\"obligations_met\"",
    ),
  )
  // ...but a dataset produced by semantic-local/2 decided predicate
  // equivalence on the sites' paths, so its record is not a global proof and
  // the plan cannot complete.
  let document = plan(
    kind=MergeRepeatedCondition,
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
