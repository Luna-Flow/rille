// End-to-end acceptance over the fixture module: inventory accounting,
// target selection, cross-file resolution, explicit ambiguity, and the
// evidence profile's proven/refuted/unknown outcomes.

///|
fn acceptance_status(args : Array[String]) -> (Int32, String) {
  try run(args[:]) catch {
    e => (e.exit_status(), e.message())
  } noraise {
    output => (0, output)
  }
}

///|
// oracle: A
test "acceptance inventory accounts for every file and package" {
  let (status, output) = acceptance_status([
    "inventory", "--module", "testdata/acceptance/repo",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"schema\": \"rille.inventory/1\""))
  assert_true(output.contains("\"accounting_violations\": []"))
  // a source directory without moon.pkg is a failed package, not an omission
  assert_true(output.contains("\"path\": \"src/nopkg/orphan.mbt\""))
  assert_true(output.contains("\"excluded\": \"package_config_missing\""))
  assert_true(output.contains("\"status\": \"failed\""))
  // parser failure is retained
  assert_true(output.contains("\"kind\": \"parser\""))
}

///|
// oracle: A
test "target-specific files are selected by target" {
  let (_, native) = acceptance_status([
    "inventory", "--module", "testdata/acceptance/repo", "--target", "native",
  ])
  let (_, js) = acceptance_status([
    "inventory", "--module", "testdata/acceptance/repo", "--target", "js",
  ])
  assert_true(native.contains("src/targets/native.mbt"))
  assert_true(native.contains("\"excluded\": \"target:native\""))
  assert_true(js.contains("src/targets/js.mbt"))
  assert_true(js.contains("\"excluded\": \"target:js\""))
}

///|
// oracle: A
test "a file scan resolves a callee from another file" {
  let (status, output) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--file", "src/alpha/extra.mbt",
    "--entry", "extra", "--depth", "1",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"entry\": \"alpha::extra\""))
  assert_true(output.contains("\"accounting_violations\": []"))
  // the callee same_name is in alpha.mbt, not the selected file
  let (graph_status, graph) = acceptance_status([
    "graph", "--module", "testdata/acceptance/repo", "--package", "alpha", "--entry",
    "extra", "--depth", "1", "--format", "tests",
  ])
  assert_eq(graph_status, 0)
  assert_true(graph.contains("src/alpha/alpha.mbt:2"))
}

///|
// oracle: A
test "an ambiguous entry is refused with candidates" {
  let (status, message) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--entry", "same_name",
  ])
  assert_eq(status, 2)
  assert_true(message.has_prefix("ambiguous entry `same_name`"))
  assert_true(message.contains("alpha"))
  assert_true(message.contains("beta"))
}

///|
// oracle: A
test "evidence separates proven atomic claims from blocked candidates" {
  let (status, output) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "evidence",
  ])
  assert_eq(status, 0)
  // No candidate is proven or refuted: without a transformation there is no
  // obligation contract. Atomic claims may still be proven.
  assert_true(output.contains("\"candidates_proven\": 0"))
  assert_true(output.contains("\"candidates_refuted\": 0"))
  assert_true(output.contains("\"candidates_unknown\": 3"))
  // stable_condition: the predicate equivalence claim is proven.
  assert_true(output.contains("\"judgment\": \"proven\""))
  assert_true(output.contains("\"proposition\": \"predicate_equivalence\""))
  // changed_state: the predicate is outside the supported subset, so no
  // stability or runtime value is claimed for it
  assert_true(
    output.contains("outside the supported subset") ||
    output.contains("a referenced value is assigned"),
  )
  assert_true(output.contains("no runtime value was compared"))
  // similar_branches: shape and effect kinds do not imply behavior
  assert_true(
    output.contains(
      "equal shapes and equal effect kinds do not imply equal behavior",
    ),
  )
  // region kind equality is an observation, never a compatibility proof
  assert_true(
    output.contains(
      "kind equality does not establish execution frequency or control dependence",
    ),
  )
  // unsupported syntax is recorded, never promoted to a proof
  assert_true(output.contains("unsupported"))
  // no candidate claims a transformation it never specified
  assert_true(output.contains("\"transformation\": null"))
}

///|
// oracle: A
test "the negative corpus proves no rewrite" {
  let (status, output) = acceptance_status([
    "scan", "--module", "testdata/acceptance/negative", "--profile", "evidence",
  ])
  assert_eq(status, 0)
  // Every repeated condition in the corpus is a rewrite trap: a changed
  // value, a shadowed binding, a loop join, an intervening call, an opaque
  // predicate, or two regions with different definitions.
  assert_true(output.contains("\"entries_total\": 6"))
  assert_true(output.contains("\"deduplicated_candidates\": 7"))
  assert_true(output.contains("\"candidates_proven\": 0"))
  assert_true(output.contains("\"candidates_unknown\": 7"))
  assert_true(output.contains("condition `current > threshold` repeats"))
  assert_true(output.contains("condition `flag && other` repeats"))
  assert_true(output.contains("the lexical bindings differ"))
  assert_true(output.contains("outside the finitely supported Boolean subset"))
  assert_true(
    output.contains(
      "equal shapes and equal effect kinds do not imply equal behavior",
    ),
  )
  // A blocked candidate never carries a transformation correctness claim.
  assert_true(output.contains("\"transformation\": null"))
  assert_true(output.contains("no transformation was specified"))
}
