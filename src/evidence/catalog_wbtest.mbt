// The proposition catalog: every proposition the evidence producers state,
// whether a record of it is marked necessary, and which judgments it may
// carry. The documentation fact checker (scripts/doccheck) checks the
// proposition tables of the evidence reference and the design manual against
// this catalog; the test below runs the producers over fixtures and checks
// the catalog against what they actually record.

///|
/// (proposition, necessary, judgments it may carry). A row whose only
/// judgment is `unknown` is never established by this release.
let proposition_catalog : Array[(String, Bool, String)] = [
  ("same_condition_text", false, "proven refuted"),
  ("same_lexical_bindings", false, "proven refuted unknown"),
  ("same_reaching_definition", false, "proven refuted unknown"),
  ("value_stability", false, "proven unknown"),
  ("same_region_kind", false, "proven refuted unknown"),
  ("region_compatibility", false, "unknown"),
  ("same_runtime_value", false, "unknown"),
  ("predicate_equivalence", true, "proven refuted unknown"),
  ("path_unsatisfiable", false, "proven refuted unknown"),
  ("path_implies_condition", false, "proven refuted unknown"),
  ("path_implies_negation", false, "proven refuted unknown"),
  ("unsupported_semantics", false, "unknown"),
  ("same_effect_kinds", false, "proven refuted unknown"),
  ("behavior_equivalence", true, "unknown"),
]

///|
/// Sources that between them reach every producer: equal and unequal
/// predicates, shadowing, an assignment, an opaque call, unreachable paths,
/// nested and shaped branches.
let catalog_sources : Array[String] = [
  prop_source(
    "  if alpha_flag && beta_flag { return 1 }\n  if alpha_flag && beta_flag { return 2 }\n",
  ),
  "pub fn f(current : Int, threshold : Int) -> Int {\n  let mut value = current\n  if value > threshold { return 1 }\n  value = value + 1\n  if value > threshold { return 2 }\n  value\n}\n",
  "pub fn f(alpha_flag : Bool) -> Int {\n  if probe(alpha_flag) { return 1 }\n  if probe(alpha_flag) { return 2 }\n  0\n}\n",
  "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n  if alpha_flag && beta_flag { return 1 }\n  let alpha_flag = !alpha_flag\n  if alpha_flag && beta_flag { return 2 }\n  0\n}\n",
  prop_source(
    "  if alpha_flag {\n    if alpha_flag && beta_flag { return 1 }\n  } else {\n    if alpha_flag && beta_flag { return 2 }\n  }\n",
  ),
  "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n  if alpha_flag {\n    touch(alpha_flag)\n    return 1\n  } else {\n    touch(beta_flag)\n    return 2\n  }\n  0\n}\n",
  "fn opaque_value(x : Bool) -> Bool { !x }\npub fn f(alpha_flag : Bool, branch_one : Bool, branch_two : Bool) -> Int {\n  let mut total = 0\n  if branch_one {\n    let local_value = alpha_flag\n    if local_value { total += 1 }\n  }\n  if branch_two {\n    let local_value = !alpha_flag\n    if local_value { total += 2 }\n  }\n  let local_value = opaque_value(alpha_flag)\n  if local_value { total += 4 }\n  total\n}\n",
  "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n  let mut n = 0\n  if alpha_flag {\n    if !alpha_flag {\n      if beta_flag { n = 1 }\n    }\n  }\n  if beta_flag { n = 2 }\n  n\n}\n",
]

///|
test "the proposition catalog is what the producers record" {
  let necessary : Map[String, Array[Bool]] = Map([])
  let judgments : Map[String, Array[String]] = Map([])
  for source in catalog_sources {
    let (dataset, _) = prop_dataset(source)
    for candidate in dataset.candidates() {
      for record in candidate.evidence_records() {
        let p = record.proposition()
        match necessary.get(p) {
          Some(flags) =>
            if !flags.contains(record.necessary()) {
              flags.push(record.necessary())
            }
          None => necessary[p] = [record.necessary()]
        }
        let j = record.judgment().text()
        match judgments.get(p) {
          Some(seen) => if !seen.contains(j) { seen.push(j) }
          None => judgments[p] = [j]
        }
      }
    }
  }
  // Every produced proposition is catalogued, with its necessary flag and
  // within its judgments; every catalogued one was produced.
  for p, flags in necessary {
    let row = proposition_catalog.iter().find_first(r => r.0 == p)
    match row {
      None => fail("the producers record \{p}, which the catalog lacks")
      Some((_, flag, allowed)) => {
        assert_eq(flags, [flag], msg=p)
        let allowed = allowed.split(" ").map(s => s.to_owned()).to_array()
        for j in judgments[p] {
          assert_true(allowed.contains(j), msg="\{p} recorded \{j}")
        }
      }
    }
  }
  for row in proposition_catalog {
    assert_true(necessary.contains(row.0), msg="\{row.0} was not produced")
  }
  // The semantic propositions are the catalog's Boolean ones.
  for p in @dataset.boolean_semantic_propositions {
    assert_true(proposition_catalog.iter().any(r => r.0 == p), msg=p)
  }
}
