// The evidence propositions are atomic and honest: each one says exactly what
// was established, a missing fact stays unknown, and no observation is turned
// into a semantic-equality claim.

///|
fn prop_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn prop_dataset(source : String) -> (@dataset.Dataset, @scan.ScanResult) raise {
  let repository = @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=[prop_file("src/p/a.mbt", source)],
        unknown_targets=[],
      ),
    ],
  )
  let scan = @scan.scan(
    repository,
    @inventory.Selection::none(),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4-review",
      commit: @graph.Known("abc"),
      module_commit: @graph.Known("def"),
    },
  )
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  (dataset, scan)
}

///|
fn prop_candidate(dataset : @dataset.Dataset) -> @dataset.Candidate raise {
  let candidates = dataset.candidates().collect()
  if candidates.length() != 1 {
    fail("expected one candidate, got " + candidates.length().to_string())
  }
  candidates[0]
}

///|
fn prop_judgment(
  candidate : @dataset.Candidate,
  proposition : String,
) -> @dataset.Judgment raise {
  let records = candidate
    .evidence_records()
    .filter(record => record.proposition() == proposition)
    .collect()
  if records.length() == 0 {
    fail("no " + proposition + " record")
  }
  records[0].judgment()
}

///|
fn prop_reason(judgment : @dataset.Judgment) -> String {
  match judgment {
    Unknown(reason~) => reason
    Refuted(reason~, ..) => reason
    Proven(verification~) => verification
  }
}

///|
/// The first candidate produced by a given rule.
fn prop_by_rule(
  dataset : @dataset.Dataset,
  rule : String,
) -> @dataset.Candidate raise {
  for candidate in dataset.candidates() {
    if candidate.rule().id() == rule {
      return candidate
    }
  }
  fail("no candidate for rule " + rule)
}

///|
fn prop_source(body : String) -> String {
  "pub fn f(alpha_flag : Bool, beta_flag : Bool, current : Int) -> Int {\n" +
  body +
  "  0\n}\n"
}

///|
// oracle: A
test "a stable pure Bool condition proves the predicate and nothing else" {
  let (dataset, _) = prop_dataset(
    prop_source(
      "  if alpha_flag && beta_flag { return 1 }\n  if alpha_flag && beta_flag { return 2 }\n",
    ),
  )
  let candidate = prop_candidate(dataset)
  assert_eq(prop_judgment(candidate, "predicate_equivalence").text(), "proven")
  assert_eq(prop_judgment(candidate, "same_lexical_bindings").text(), "proven")
  assert_eq(
    prop_judgment(candidate, "same_reaching_definition").text(),
    "proven",
  )
  assert_eq(prop_judgment(candidate, "value_stability").text(), "proven")
  // No runtime value and no transformation are claimed.
  assert_eq(prop_judgment(candidate, "same_runtime_value").text(), "unknown")
  assert_eq(candidate.transformation(), None)
  assert_eq(candidate.transformation_correctness().text(), "unknown")
  assert_eq(candidate.obligation_status().text(), "unknown")
}

///|
// oracle: A
test "an assignment between occurrences leaves the runtime value unknown" {
  // The assignment could be the identity, so the definitions differ without a
  // concrete value difference.
  let (dataset, _) = prop_dataset(
    "pub fn f(current : Int, threshold : Int) -> Int {\n" +
    "  let mut value = current\n" +
    "  if value > threshold { return 1 }\n" +
    "  value = value + 1\n" +
    "  if value > threshold { return 2 }\n" +
    "  value\n}\n",
  )
  let candidate = prop_candidate(dataset)
  assert_eq(prop_judgment(candidate, "same_runtime_value").text(), "unknown")
  let reason = prop_reason(prop_judgment(candidate, "same_runtime_value"))
  assert_true(!reason.contains("refuted"))
  // The opaque comparison stays outside the Boolean subset.
  assert_eq(prop_judgment(candidate, "predicate_equivalence").text(), "unknown")
  assert_true(
    prop_reason(prop_judgment(candidate, "predicate_equivalence")).contains(
      "outside the finitely supported Boolean subset",
    ),
  )
  // No purity is inferred from an expression with no supported binding.
  assert_eq(prop_judgment(candidate, "value_stability").text(), "unknown")
}

///|
// oracle: A
test "an opaque call is never a pure predicate" {
  // `probe()` has no bindings at all: empty bindings are not evidence of
  // purity, so neither stability nor a runtime value may be claimed.
  let (dataset, _) = prop_dataset(
    "pub fn f(alpha_flag : Bool) -> Int {\n" +
    "  if probe(alpha_flag) { return 1 }\n" +
    "  if probe(alpha_flag) { return 2 }\n" +
    "  0\n}\n",
  )
  let candidate = prop_candidate(dataset)
  for
    proposition in [
      "value_stability", "same_runtime_value", "predicate_equivalence",
    ] {
    assert_eq(prop_judgment(candidate, proposition).text(), "unknown")
  }
  let stability = prop_reason(prop_judgment(candidate, "value_stability"))
  assert_true(
    stability.contains("no supported Boolean binding") ||
    stability.contains("outside the supported subset"),
  )
}

///|
// oracle: A
test "shadowing is a different binding, not a different value claim" {
  let (dataset, _) = prop_dataset(
    "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
    "  if alpha_flag && beta_flag { return 1 }\n" +
    "  let alpha_flag = !alpha_flag\n" +
    "  if alpha_flag && beta_flag { return 2 }\n" +
    "  0\n}\n",
  )
  let candidate = prop_candidate(dataset)
  assert_eq(prop_judgment(candidate, "same_condition_text").text(), "proven")
  assert_eq(prop_judgment(candidate, "same_lexical_bindings").text(), "refuted")
  assert_eq(prop_judgment(candidate, "same_runtime_value").text(), "unknown")
  // A refuted binding observation is not a refuted rewrite: no obligation
  // contract exists, so the candidate stays unknown.
  assert_eq(candidate.obligation_status().text(), "unknown")
}

///|
// oracle: A
test "predicate equivalence compares every condition site" {
  // Three occurrences of one condition: all three must be compared, not
  // just the first pair.
  let (dataset, _) = prop_dataset(
    "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
    "  if alpha_flag && beta_flag { return 1 }\n" +
    "  if alpha_flag && beta_flag { return 2 }\n" +
    "  if alpha_flag && beta_flag { return 3 }\n" +
    "  0\n}\n",
  )
  let candidate = prop_candidate(dataset)
  let judgment = prop_judgment(candidate, "predicate_equivalence")
  assert_eq(judgment.text(), "proven")
  // Two comparisons plus the reference site: the count is the evidence that
  // every site took part.
  assert_true(prop_reason(judgment).contains("all 3 condition sites"))
}

///|
// oracle: A
test "equal region kinds prove only kind equality" {
  let (dataset, _) = prop_dataset(
    prop_source(
      "  if alpha_flag {\n    if alpha_flag && beta_flag { return 1 }\n  } else {\n    if alpha_flag && beta_flag { return 2 }\n  }\n",
    ),
  )
  // The nested-if shape finding and the repeated-condition finding are two
  // candidates; this test is about the repeated condition.
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  let kinds = prop_judgment(candidate, "same_region_kind")
  if kinds.text() == "proven" {
    assert_true(prop_reason(kinds).contains("same execution-region kind"))
  }
  // Compatibility itself is never proven or refuted from kind equality.
  let compatibility = prop_judgment(candidate, "region_compatibility")
  assert_eq(compatibility.text(), "unknown")
  assert_true(
    prop_reason(compatibility).contains(
      "kind equality does not establish execution frequency or control dependence",
    ),
  )
}

///|
// oracle: A
test "equal effect kinds are not effect preservation" {
  // Both branches call an unknown function: the effect category sets match,
  // which is exactly what `same_effect_kinds` may report. It says nothing
  // about order, allocation, termination or safe merging.
  let (dataset, _) = prop_dataset(
    "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
    "  if alpha_flag {\n    touch(alpha_flag)\n    return 1\n  } else {\n    touch(beta_flag)\n    return 2\n  }\n  0\n}\n",
  )
  let candidate = prop_by_rule(dataset, "structural/similar_branch_shape")
  let effect = prop_judgment(candidate, "same_effect_kinds")
  // Whatever the categories say, behavior equivalence is never claimed.
  assert_true(effect.text() == "proven" || effect.text() == "unknown")
  assert_eq(prop_judgment(candidate, "behavior_equivalence").text(), "unknown")
  for record in candidate.evidence_records() {
    assert_true(!record.proposition().contains("effect_preservation"))
  }
}

///|
// oracle: A
test "an unsupported scrutinee is recorded, never proven" {
  // The HashMap grow-check shape: a match on an opaque value is outside the
  // supported subset, so no predicate or runtime claim may be made.
  let (dataset, _) = prop_dataset(
    "pub fn f(alpha_flag : Bool, value : Int) -> Int {\n" +
    "  match value {\n    0 => return 1\n    _ => return 2\n  }\n  0\n}\n",
  )
  // A match produces no repeated-condition candidate at all: the rule needs a
  // repeated condition, and the scan must not invent one.
  assert_eq(dataset.candidates().collect().length(), 0)
  assert_eq(dataset.entries().collect().length(), 1)
}

///|
// Regression: the universal claim must cover all sites, not just the subset
// of sites the analyzer happened to understand. Use the real scan pipeline.
test "global predicate with an opaque third alias is unknown" {
  let source =
    #|fn opaque_value(x : Bool) -> Bool { !x }
    #|pub fn f(alpha_flag : Bool, branch_one : Bool, branch_two : Bool) -> Int {
    #|  let mut total = 0
    #|  if branch_one {
    #|    let local_value = alpha_flag
    #|    if local_value { total += 1 }
    #|  }
    #|  if branch_two {
    #|    let local_value = alpha_flag
    #|    if local_value { total += 2 }
    #|  }
    #|  let local_value = opaque_value(alpha_flag)
    #|  if local_value { total += 4 }
    #|  total
    #|}
  let (dataset, _) = prop_dataset(source)
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  assert_eq(candidate.sites().collect().length(), 3)
  assert_eq(prop_judgment(candidate, "predicate_equivalence").text(), "unknown")
}

///|
test "a supported unequal pair refutes despite an unsupported third alias" {
  let source =
    #|fn opaque_value(x : Bool) -> Bool { !x }
    #|pub fn f(alpha_flag : Bool, branch_one : Bool, branch_two : Bool) -> Int {
    #|  let mut total = 0
    #|  if branch_one {
    #|    let local_value = alpha_flag
    #|    if local_value { total += 1 }
    #|  }
    #|  if branch_two {
    #|    let local_value = !alpha_flag
    #|    if local_value { total += 2 }
    #|  }
    #|  let local_value = opaque_value(alpha_flag)
    #|  if local_value { total += 4 }
    #|  total
    #|}
  let (dataset, _) = prop_dataset(source)
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  assert_eq(candidate.sites().collect().length(), 3)
  let judgment = prop_judgment(candidate, "predicate_equivalence")
  assert_eq(judgment.text(), "refuted")
  match judgment {
    Refuted(counterexample~, reason~) => {
      assert_true(counterexample.length() > 0)
      assert_true(reason.contains("site="))
    }
    _ => fail("expected an actual counterexample")
  }
}
