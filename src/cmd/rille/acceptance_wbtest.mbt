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

///|
/// Writes a fresh evidence dataset for `semantics` and returns its directory.
fn compact_fixture(name : String) -> String raise {
  let dir = "_build/compact-cli/" + name
  integrity_remove_tree(dir)
  ignore(
    run(
      [
        "scan", "--module", "testdata/acceptance/repo", "--package", "semantics",
        "--profile", "evidence", "--out", dir, "--format", "summary",
      ][:],
    ),
  )
  dir
}

///|
// oracle: A
test "scan summary is one bounded object without the manifest" {
  let dir = "_build/compact-cli/summary"
  integrity_remove_tree(dir)
  let (status, output) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--package", "semantics", "--profile",
    "evidence", "--out", dir, "--format", "summary",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"schema\":\"rille.scan-summary/1\""))
  assert_true(output.contains("\"manifest_path\":\"manifest.json\""))
  assert_true(output.contains("\"statistics\""))
  assert_true(output.contains("\"diagnostic_counts\""))
  // The summary never embeds the manifest, a graph or an evidence payload.
  assert_true(!output.contains("\"artifact_refs\""))
  assert_true(!output.contains("\"source_inputs\""))
  assert_true(!output.contains("\"nodes\""))
  assert_true(output.length() < 4096)
  // The scan really persisted the dataset.
  let (validated, report) = acceptance_status(["validate", "--db", dir])
  assert_eq(validated, 0)
  assert_true(report.contains("\"ok\":true"))
}

///|
// oracle: A
test "scan summary requires --out" {
  let (status, message) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--format", "summary",
  ])
  assert_true(status != 0)
  assert_true(message.contains("--format summary needs --out"))
}

///|
// oracle: A
test "inventory summary counts a selected scope without dumping declarations" {
  let (status, output) = acceptance_status([
    "inventory", "--module", "testdata/acceptance/repo", "--format", "summary", "--package",
    "semantics",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"schema\":\"rille.inventory-summary/1\""))
  assert_true(output.contains("\"packages\":[\"semantics\"]"))
  assert_true(output.contains("\"complete_claim\":\"all_files_known\""))
  assert_true(output.contains("\"by_kind\""))
  // No individual declaration or file path is listed.
  assert_true(!output.contains("semantics/stable_condition"))
  assert_true(output.length() < 4096)
}

///|
// oracle: A
test "an unknown package selector is a usage error" {
  let (status, message) = acceptance_status([
    "inventory", "--module", "testdata/acceptance/repo", "--format", "summary", "--package",
    "semantic",
  ])
  assert_true(status != 0)
  assert_true(message.contains("unknown package"))
}

///|
// oracle: A
test "compact findings carry one exact first site and unique packages" {
  let dir = compact_fixture("compact")
  let (status, output) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "5",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"schema\":\"rille.findings/2\""))
  assert_true(output.contains("\"first_site\""))
  assert_true(output.contains("\"file\":\"src/semantics/semantics.mbt\""))
  // The changed_state candidate reports the earlier of its two spans.
  assert_true(output.contains("\"start\":[13,3]"))
  // One distinct package and file per candidate, no repeated strings.
  assert_true(output.contains("\"packages\":[\"Test/acceptance/semantics\"]"))
  assert_true(output.contains("\"next_action\":\"inspect_evidence\""))
  assert_true(output.contains("\"distinct_site_count\":2"))
}

///|
// oracle: A
test "grouped findings agree with the compact page" {
  let dir = compact_fixture("groups")
  let (_, compact) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "100",
  ])
  let (status, groups) = acceptance_status([
    "findings", "--db", dir, "--group-by", "rule",
  ])
  assert_eq(status, 0)
  assert_true(groups.contains("\"schema\":\"rille.finding-groups/1\""))
  assert_true(groups.contains("\"selected_total\":3"))
  // Three candidates, two rules: the total candidate count in the groups is 3.
  assert_true(groups.contains("\"candidate_count\":2"))
  assert_true(groups.contains("\"candidate_count\":1"))
  // The compact page and the groups describe the same candidates.
  assert_true(compact.contains("\"total\":3"))
  assert_true(groups.length() < compact.length())
}

///|
// oracle: A
test "group mode rejects a limit" {
  let dir = compact_fixture("group-limit")
  let (status, message) = acceptance_status([
    "findings", "--db", dir, "--group-by", "rule", "--limit", "2",
  ])
  assert_true(status != 0)
  assert_true(message.contains("--group-by takes no --limit"))
}

///|
// oracle: A
test "batch inspect returns one envelope and refuses an unknown id" {
  let dir = compact_fixture("batch")
  let (_, compact) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "2",
  ])
  let first = match compact.find("\"id\":\"cand-") {
    Some(index) => {
      let rest = compact.clamped_view(start=index + 6)
      let text = rest.to_owned()
      match text.find("\"") {
        Some(end) => text[:end].to_owned()
        None => fail("no closing quote")
      }
    }
    None => fail("no candidate id in the compact page")
  }
  let (status, output) = acceptance_status([
    "inspect", "--db", dir, "--id", first, "--id", first, "--view", "summary",
  ])
  // A repeated id is refused rather than returned twice.
  assert_true(status != 0)
  assert_true(output.contains("duplicate --id"))
  let (ok, envelope) = acceptance_status([
    "inspect", "--db", dir, "--id", first, "--view", "summary",
  ])
  assert_eq(ok, 0)
  // One id keeps the single inspect shape, not a batch envelope.
  assert_true(envelope.contains("\"schema\":\"rille.inspect/1\""))
  assert_true(!envelope.contains("rille.inspect-batch/1"))
}

///|
// oracle: A
test "a compact page never exceeds its byte budget" {
  let dir = compact_fixture("budget")
  let (status, output) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "5", "--max-output-bytes",
    "2000",
  ])
  assert_eq(status, 0)
  // The budget is over the serialized bytes plus the newline.
  assert_true(output.length() <= 2000)
  assert_true(output.contains("\"schema\":\"rille.findings/2\""))
  // A budget that cannot hold even one candidate is an error, never an
  // oversized success.
  let (refused, message) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "5", "--max-output-bytes",
    "10",
  ])
  assert_true(refused != 0)
  assert_true(message.contains("max_output_bytes"))
}

///|
// oracle: A
test "the legacy findings page is unchanged" {
  let dir = compact_fixture("legacy")
  let (status, output) = acceptance_status([
    "findings", "--db", dir, "--limit", "3",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"schema\":\"rille.findings/1\""))
  // The legacy summary keeps its shape: no first_site, no evidence summary.
  assert_true(!output.contains("\"first_site\""))
  assert_true(!output.contains("\"evidence_summary\""))
  assert_true(output.contains("\"sort_key\""))
}

///|
/// Every `cand-...` id in a JSON page, in the order they appear.
fn compact_cli_ids(page : String) -> Array[String] {
  let ids : Array[String] = []
  let mut offset = 0
  while true {
    let rest = page.clamped_view(start=offset)
    match rest.to_owned().find("\"id\":\"cand-") {
      Some(index) => {
        let from = offset + index + 6
        let tail = page.clamped_view(start=from).to_owned()
        match tail.find("\"") {
          Some(end) => {
            ids.push(tail[:end].to_owned())
            offset = from + end + 1
          }
          None => break
        }
      }
      None => break
    }
  }
  ids
}

///|
/// The exact number of bytes the CLI prints: the compact JSON plus its newline.
fn compact_cli_bytes(text : String) -> Int32 {
  @dataset.utf8_length(text)
}

///|
// oracle: A
test "inspect budgets: one id, every view, exact bytes" {
  let dir = compact_fixture("inspect-budget")
  let (_, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "1",
  ])
  let id = match page.find("\"id\":\"cand-") {
    Some(index) => {
      let rest = page.clamped_view(start=index + 6).to_owned()
      match rest.find("\"") {
        Some(end) => rest[:end].to_owned()
        None => fail("no closing quote")
      }
    }
    None => fail("no candidate id")
  }
  for view in ["summary", "evidence", "graph"] {
    let (unbounded_status, unbounded) = acceptance_status([
      "inspect", "--db", dir, "--id", id, "--view", view,
    ])
    assert_eq(unbounded_status, 0)
    let exact = compact_cli_bytes(unbounded)
    let (at_budget_status, at_budget) = acceptance_status([
      "inspect",
      "--db",
      dir,
      "--id",
      id,
      "--view",
      view,
      "--max-output-bytes",
      exact.to_string(),
    ])
    assert_eq(at_budget_status, 0)
    assert_eq(at_budget, unbounded)
    let (above_status, above) = acceptance_status([
      "inspect",
      "--db",
      dir,
      "--id",
      id,
      "--view",
      view,
      "--max-output-bytes",
      (exact + 1).to_string(),
    ])
    assert_eq(above_status, 0)
    assert_eq(above, unbounded)
    if exact > 1 {
      let (under_status, message) = acceptance_status([
        "inspect",
        "--db",
        dir,
        "--id",
        id,
        "--view",
        view,
        "--max-output-bytes",
        (exact - 1).to_string(),
      ])
      assert_true(under_status != 0)
      assert_true(message.contains("max_output_bytes"))
    }
  }
}

///|
// oracle: A
test "inspect budgets: two ids are held to one envelope budget" {
  let dir = compact_fixture("inspect-batch-budget")
  let (_, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "2",
  ])
  let ids = compact_cli_ids(page)
  if ids.length() < 2 {
    fail("the fixture must have at least two candidates")
  }
  let first = ids[0]
  let second = ids[1]
  let (status, envelope) = acceptance_status([
    "inspect", "--db", dir, "--id", first, "--id", second, "--view", "summary",
  ])
  assert_eq(status, 0)
  assert_true(envelope.contains("\"schema\":\"rille.inspect-batch/1\""))
  let exact = compact_cli_bytes(envelope)
  let (fits, same) = acceptance_status([
    "inspect",
    "--db",
    dir,
    "--id",
    first,
    "--id",
    second,
    "--view",
    "summary",
    "--max-output-bytes",
    exact.to_string(),
  ])
  assert_eq(fits, 0)
  assert_eq(same, envelope)
  let (refused, message) = acceptance_status([
    "inspect",
    "--db",
    dir,
    "--id",
    first,
    "--id",
    second,
    "--view",
    "summary",
    "--max-output-bytes",
    (exact - 1).to_string(),
  ])
  assert_true(refused != 0)
  assert_true(message.contains("max_output_bytes"))
}

///|
// oracle: A
test "inspect budgets: an invalid budget is refused" {
  let dir = compact_fixture("inspect-budget-invalid")
  let (_, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "1",
  ])
  let id = match page.find("\"id\":\"cand-") {
    Some(index) => {
      let rest = page.clamped_view(start=index + 6).to_owned()
      match rest.find("\"") {
        Some(end) => rest[:end].to_owned()
        None => fail("no closing quote")
      }
    }
    None => fail("no candidate id")
  }
  let (status, message) = acceptance_status([
    "inspect", "--db", dir, "--id", id, "--max-output-bytes", "0",
  ])
  assert_true(status != 0)
  assert_true(message.contains("max-output-bytes"))
}

///|
// oracle: A
test "scan: a declaration id selects exactly one entry" {
  let dir = "_build/compact-cli/declaration-id"
  integrity_remove_tree(dir)
  let (status, output) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--declaration-id", "semantics:src/semantics/semantics.mbt:11:1 changed_state kind=fn",
    "--profile", "evidence", "--out", dir, "--format", "summary",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"selected\":1"))
  assert_true(output.contains("\"complete\":1"))
  assert_true(output.contains("\"invariant_ok\":true"))
  assert_true(output.contains("\"failures\":[]"))
  // The dataset really holds that one entry.
  let (_, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "10",
  ])
  assert_true(page.contains("\"total\":1"))
  assert_true(page.contains("changed_state"))
}

///|
// oracle: A
test "scan: a malformed or unknown declaration id is refused" {
  let (malformed, malformed_message) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--declaration-id", "semantics:src/semantics/semantics.mbt:11:1 changed_state",
  ])
  assert_true(malformed != 0)
  assert_true(malformed_message.contains("kind="))
  let dir = "_build/compact-cli/declaration-missing"
  integrity_remove_tree(dir)
  let (missing, missing_message) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--declaration-id", "semantics:src/semantics/semantics.mbt:99:1 absent kind=fn",
    "--profile", "evidence", "--out", dir, "--format", "summary",
  ])
  assert_true(missing != 0)
  assert_true(missing_message.contains("no declaration"))
  // A rejected selector writes nothing.
  assert_true(!@fs.path_exists(dir))
}

///|
// oracle: A
test "scan: partial and failed entries are accounted for, not hidden" {
  let dir = "_build/compact-cli/coverage"
  integrity_remove_tree(dir)
  let (status, output) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--profile", "evidence", "--out",
    dir, "--format", "summary",
  ])
  assert_eq(status, 0)
  assert_true(output.contains("\"invariant_ok\":true"))
  assert_true(output.contains("\"selected\":15"))
  assert_true(output.contains("\"bucket_sum\":15"))
  // The broken package is a partial entry with its reason and canonical id.
  assert_true(output.contains("\"partial\":1"))
  assert_true(output.contains("the declaration's file has parser diagnostics"))
  assert_true(
    output.contains("broken:src/broken/broken.mbt:1:1 broken kind=fn"),
  )
  // No entry is silently complete: by_status accounts for every selected one.
  assert_true(output.contains("\"by_declaration_kind\""))
}

///|
// oracle: A
test "scan: an entry name and its declaration id select the same entry" {
  let by_name = "_build/compact-cli/select-name"
  let by_id = "_build/compact-cli/select-id"
  integrity_remove_tree(by_name)
  integrity_remove_tree(by_id)
  let (name_status, name_page) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--entry", "changed_state", "--profile",
    "evidence", "--out", by_name, "--format", "summary",
  ])
  assert_eq(name_status, 0)
  let (id_status, id_page) = acceptance_status([
    "scan", "--module", "testdata/acceptance/repo", "--declaration-id", "semantics:src/semantics/semantics.mbt:11:1 changed_state kind=fn",
    "--profile", "evidence", "--out", by_id, "--format", "summary",
  ])
  assert_eq(id_status, 0)
  // Same accounting for both selectors.
  assert_true(name_page.contains("\"selected\":1"))
  assert_true(id_page.contains("\"selected\":1"))
  assert_true(name_page.contains("\"complete\":1"))
  assert_true(id_page.contains("\"complete\":1"))
}

///|
/// A fresh evidence dataset holding exactly the entry `entry`, and the id of
/// its one candidate.
fn obligation_fixture(name : String, entry : String) -> (String, String) raise {
  let dir = "_build/compact-cli/" + name
  integrity_remove_tree(dir)
  ignore(
    run(
      [
        "scan", "--module", "testdata/acceptance/repo", "--entry", entry, "--profile",
        "evidence", "--out", dir, "--format", "summary",
      ][:],
    ),
  )
  let (_, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "5",
  ])
  match compact_cli_ids(page) {
    [id, ..] => (dir, id)
    [] => fail("no candidate for the entry " + entry)
  }
}

///|
// oracle: A
test "obligations: a plan states what holds and what was never established" {
  let (dir, id) = obligation_fixture("obligations-stable", "stable_condition")
  let (status, plan) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "merge_repeated_condition",
  ])
  assert_eq(status, 0)
  assert_true(plan.contains("\"schema\":\"rille.obligations/1\""))
  assert_true(plan.contains("\"kind\":\"remove_repeated_condition\""))
  // The old working-tree string is reported as a deprecated alias, never as
  // the kind's name.
  assert_true(plan.contains("\"alias\":\"merge_repeated_condition\""))
  // The table is the repeated-condition contract: the global predicate row is
  // the only one an analyzer record can discharge today.
  assert_true(
    plan.contains(
      "\"obligation\":\"remove_repeated_condition.predicate_equivalence\"",
    ),
  )
  assert_true(
    plan.contains(
      "\"obligation\":\"remove_repeated_condition.path_execution_preserved\"",
    ),
  )
  // stable_condition: the predicate is proven over all sites under one
  // program model; the two table-only rows are missing and the two rows that
  // need a concrete proposal are unknown (`proposal_scope_missing`), so the
  // plan is incomplete.
  assert_true(plan.contains("\"status\":\"incomplete\""))
  assert_true(plan.contains("\"proven\":1"))
  assert_true(plan.contains("\"missing\":2"))
  assert_true(plan.contains("\"unknown\":2"))
  assert_true(plan.contains("proposal_scope_missing"))
  assert_true(plan.contains("\"scope\":\"all_sites\""))
  assert_true(plan.contains("\"required_oracle\""))
  // No aggregate of a plan ever certifies the rewrite.
  assert_true(plan.contains("\"certifies_transformation\":false"))
  assert_true(
    plan.contains("\"transformation_correctness\":{\"judgment\":\"unknown\""),
  )
}

///|
// oracle: B
test "obligations: a changing-state candidate is never certified" {
  let (dir, id) = obligation_fixture("obligations-changed", "changed_state")
  let (status, plan) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "merge_repeated_condition",
  ])
  assert_eq(status, 0)
  // changed_state compares `current > threshold`, which is outside the finite
  // Boolean subset: the global predicate record is undecided, so the row is
  // unknown and names its oracle, neither a proof nor a refutation.
  assert_true(
    plan.contains(
      "\"obligation\":\"remove_repeated_condition.predicate_equivalence\"",
    ),
  )
  assert_true(plan.contains("outside the finitely supported Boolean subset"))
  assert_true(plan.contains("\"proven\":0"))
  assert_true(plan.contains("\"status\":\"incomplete\""))
  assert_true(!plan.contains("\"status\":\"obligations_met\""))
  assert_true(plan.contains("exhaustive finite Boolean enumeration"))
  assert_true(plan.contains("\"certifies_transformation\":false"))
}

///|
// oracle: B
test "obligations: a shape finding can never discharge behaviour equivalence" {
  let (dir, id) = obligation_fixture("obligations-shape", "similar_branches")
  let (status, plan) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "merge_similar_branches",
  ])
  assert_eq(status, 0)
  assert_true(plan.contains("\"kind\":\"merge_branches\""))
  assert_true(plan.contains("\"alias\":\"merge_similar_branches\""))
  // The shape table is planned in full and says what each row needs; none of
  // its rows has an analyzer proposition, so none can be discharged here.
  assert_true(
    plan.contains("\"obligation\":\"merge_branches.branch_path_relation\""),
  )
  assert_true(
    plan.contains("\"obligation\":\"merge_branches.result_equivalence\""),
  )
  assert_true(plan.contains("\"status\":\"incomplete\""))
  assert_true(plan.contains("\"missing\":5"))
  assert_true(plan.contains("\"unknown\":1"))
  // The producer's necessary behaviour_equivalence record is not a row of
  // this table: it is listed and keeps the plan open.
  assert_true(plan.contains("\"necessary_not_planned\":{\"count\":1"))
  assert_true(plan.contains("\"certifies_transformation\":false"))
  // A plan for another rule is refused instead of silently planned.
  let (mismatch, message) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "fuse_loops",
  ])
  assert_true(mismatch != 0)
  assert_true(
    message.contains("does not apply to rule structural/similar_branch_shape"),
  )
  assert_true(message.contains("merge_branches"))
}

///|
// oracle: A
test "obligations: a kind, an id, a profile and a budget are refused" {
  let (dir, id) = obligation_fixture("obligations-refusals", "stable_condition")
  let (unknown_kind, unknown_kind_message) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "rename_variable",
  ])
  assert_true(unknown_kind != 0)
  assert_true(unknown_kind_message.contains("remove_repeated_condition"))
  assert_true(unknown_kind_message.contains("merge_branches"))
  let (unknown_id, unknown_id_message) = acceptance_status([
    "obligations", "--db", dir, "--id", "cand-deadbeef", "--kind", "merge_repeated_condition",
  ])
  assert_true(unknown_id != 0)
  assert_true(unknown_id_message.contains("no candidate"))
  // A dataset that holds no evidence is refused with the command that fixes
  // it, instead of six `missing` obligations that read like a verdict.
  let structural = "_build/compact-cli/obligations-structural"
  integrity_remove_tree(structural)
  ignore(
    run(
      [
        "scan", "--module", "testdata/acceptance/repo", "--entry", "stable_condition",
        "--out", structural, "--format", "summary",
      ][:],
    ),
  )
  let (structural_status, structural_message) = acceptance_status([
    "obligations", "--db", structural, "--id", id, "--kind", "merge_repeated_condition",
  ])
  assert_true(structural_status != 0)
  assert_true(structural_message.contains("--profile evidence"))
  // The budget is the exact printed size plus its newline, as for inspect.
  let (_, plan) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "merge_repeated_condition",
  ])
  let exact = compact_cli_bytes(plan)
  let (too_small, too_small_message) = acceptance_status([
    "obligations",
    "--db",
    dir,
    "--id",
    id,
    "--kind",
    "merge_repeated_condition",
    "--max-output-bytes",
    (exact - 1).to_string(),
  ])
  assert_true(too_small != 0)
  assert_true(too_small_message.contains("max_output_bytes"))
  let (at_budget, _) = acceptance_status([
    "obligations",
    "--db",
    dir,
    "--id",
    id,
    "--kind",
    "merge_repeated_condition",
    "--max-output-bytes",
    exact.to_string(),
  ])
  assert_eq(at_budget, 0)
}

///|
// oracle: B
test "a structural dataset reports no evidence rather than a zero" {
  let dir = "_build/compact-cli/structural-evidence"
  integrity_remove_tree(dir)
  ignore(
    run(
      [
        "scan", "--module", "testdata/acceptance/repo", "--entry", "stable_condition",
        "--out", dir, "--format", "summary",
      ][:],
    ),
  )
  let (status, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--with-evidence", "--limit",
    "1",
  ])
  assert_eq(status, 0)
  // The dataset holds no evidence records at all: the summary says so instead
  // of reporting zero proven and zero refuted as if it had looked.
  assert_true(page.contains("\"status\":\"not_requested\""))
  assert_true(page.contains("\"proven\":null"))
}

///|
/// The evidence of the one repeated-condition candidate of `entry`, so a test
/// can assert on that candidate's own propositions instead of a concatenation.
fn boolean_pair_evidence(name : String, entry : String) -> String raise {
  let dir = "_build/compact-cli/" + name
  integrity_remove_tree(dir)
  ignore(
    run(
      [
        "scan", "--module", "testdata/acceptance/boolean", "--entry", entry, "--profile",
        "evidence", "--out", dir, "--format", "summary",
      ][:],
    ),
  )
  let (_, page) = acceptance_status([
    "findings", "--db", dir, "--format", "compact", "--limit", "20",
  ])
  for id in compact_cli_ids(page) {
    let (_, evidence) = acceptance_status([
      "inspect", "--db", dir, "--id", id, "--view", "evidence",
    ])
    if evidence.contains("\"proposition\":\"same_condition_text\"") {
      return evidence
    }
  }
  fail("no repeated-condition candidate in " + entry)
}

///|
/// Whether two Bool-valued functions of three parameters disagree on some
/// assignment. The enumeration is plain MoonBit `Bool` arithmetic, independent
/// of the reason evaluator, so it checks the analyzer's verdict instead of
/// agreeing with it by construction.
fn disagree_3(
  f : (Bool, Bool, Bool) -> Bool,
  g : (Bool, Bool, Bool) -> Bool,
) -> Bool {
  for a in [false, true] {
    for b in [false, true] {
      for c in [false, true] {
        if f(a, b, c) != g(a, b, c) {
          return true
        }
      }
    }
  }
  false
}

///|
// oracle: A
// Global Boolean equivalence is a universal statement over the model. A path
// that reaches a site never changes it: two conditions that agree on the
// intersection of their paths, or on an empty intersection, are still not
// equivalent. This test pins both cases the review reproduced.
test "boolean evidence: equivalence is global, not path-conditioned" {
  // `disjoint_alias`: the two `local_value` sites project to `alpha_flag` and
  // `beta_flag`, under the paths `branch_flag` and `!branch_flag`. The
  // intersection is empty, so a path-conditioned reading calls them equal.
  let disjoint = boolean_pair_evidence("boolean-disjoint", "disjoint_alias")
  assert_true(
    disjoint.contains(
      "\"proposition\":\"predicate_equivalence\",\"judgment\":{\"judgment\":\"refuted\"",
    ),
  )
  assert_true(disjoint.contains("are not equivalent"))
  assert_true(disjoint.contains("\"counterexample\""))
  assert_true(!disjoint.contains("under the recorded path facts"))
  // `overlap_alias`: the intersection is satisfiable, and the two aliases
  // still name different parameters, so the pair is refuted as well.
  let overlap = boolean_pair_evidence("boolean-overlap", "overlap_alias")
  assert_true(
    overlap.contains(
      "\"proposition\":\"predicate_equivalence\",\"judgment\":{\"judgment\":\"refuted\"",
    ),
  )
  assert_true(overlap.contains("\"counterexample\""))
  // A genuinely identical pair stays proven, and says so in global terms.
  let repeated = boolean_pair_evidence("boolean-path", "path_pair")
  assert_true(
    repeated.contains(
      "\"proposition\":\"predicate_equivalence\",\"judgment\":{\"judgment\":\"proven\"",
    ),
  )
  assert_true(repeated.contains("condition sites are equivalent"))
  assert_true(!repeated.contains("under the recorded path facts"))
  // Independent reference: plain enumeration finds a disagreement between
  // `alpha_flag` and `beta_flag` - which is what `disjoint_alias` and
  // `overlap_alias` compare after substitution - and none between a formula and
  // itself, which is what `path_pair` compares.
  assert_true(disagree_3((a, _b, _p) => a, (_a, b, _p) => b))
  assert_false(disagree_3((a, b, _p) => a && b, (a, b, _p) => a && b))
  // The model version is part of the evidence identity.
  assert_true(repeated.contains(@semantic.model_version))
}

///|
// oracle: A
// R2-1.4: a stored evidence dataset carries typed subjects that the full
// validator accepts; global predicate records are about all sites, local path
// records about one exact site each, and no transformation is certified.
test "boolean evidence: stored subjects are typed, scoped and validated" {
  let dir = "_build/compact-cli/boolean-subjects"
  integrity_remove_tree(dir)
  ignore(
    run(
      [
        "scan", "--module", "testdata/acceptance/boolean", "--entry", "path_pair",
        "--profile", "evidence", "--out", dir, "--format", "summary",
      ][:],
    ),
  )
  let (validated, report) = acceptance_status(["validate", "--db", dir])
  assert_eq(validated, 0)
  assert_true(report.contains("\"ok\":true"))
  let evidence = boolean_pair_evidence("boolean-subjects-view", "path_pair")
  assert_true(evidence.contains("\"schema\":\"rille.evidence_subject/1\""))
  assert_true(evidence.contains("\"scope\":\"all_sites\""))
  assert_true(evidence.contains("\"scope\":\"exact_site\""))
  assert_true(evidence.contains("\"proposition\":\"path_unsatisfiable\""))
  assert_true(evidence.contains("\"proposition\":\"path_implies_condition\""))
  assert_true(evidence.contains("\"proposition\":\"path_implies_negation\""))
  // Both `alpha_flag && beta_flag` sites sit under `flag`; neither path
  // implies the condition, so the local implication is refuted at each site,
  // while the global predicate is proven over both sites.
  assert_true(
    evidence.contains(
      "\"proposition\":\"predicate_equivalence\",\"judgment\":{\"judgment\":\"proven\"",
    ),
  )
  assert_true(
    evidence.contains(
      "\"proposition\":\"path_implies_condition\",\"judgment\":{\"judgment\":\"refuted\"",
    ),
  )
  assert_true(
    !evidence.contains(
      "\"transformation_correctness\":{\"judgment\":\"proven\"",
    ),
  )
}

///|
// oracle: A
// R2-2: the public plan takes only the reader's validated set, and refuses a
// set read for another candidate; `--site` resolves one exact site.
test "obligations: direct library calls cannot plan with a foreign evidence set" {
  let (dir, id) = obligation_fixture("obligations-direct", "stable_condition")
  let view = read_metadata(dir)
  let io = @dataset.QueryIo::new(loader=payload_loader(dir, view.manifest()))
  let candidate = view.candidate(id~)
  let evidence = view.evidence_set(id~, io~)
  assert_eq(evidence.candidate(), id)
  // Regression: the reader once looked for a manifest key the writer never
  // emits, so every set carried an empty model version and no proof could be
  // admitted.
  assert_eq(view.semantic_model_version(), @semantic.model_version)
  assert_eq(evidence.semantic_version(), @semantic.model_version)
  let plan = @obligation.plan(
    kind=@obligation.RewriteKind::RemoveRepeatedCondition,
    candidate~,
    evidence~,
  )
  assert_true(plan.stringify().contains("\"certifies_transformation\":false"))
  // Another candidate's record with this set is refused, not planned.
  let other = candidate.stringify().replace_all(old=id, new="cand-other")
  let foreign = @dataset.parse_json(other)
  let refused = try {
    ignore(
      @obligation.plan(
        kind=@obligation.RewriteKind::RemoveRepeatedCondition,
        candidate=foreign,
        evidence~,
      ),
    )
    false
  } catch {
    @obligation.ObligationError::EvidenceMismatch(..) => true
    _ => false
  }
  assert_true(refused)
}

///|
// oracle: A
test "obligations: remove_unreachable_branch needs one exact site" {
  let (dir, id) = obligation_fixture("obligations-site", "stable_condition")
  let (status, plan) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "remove_unreachable_branch",
  ])
  assert_eq(status, 0)
  assert_true(plan.contains("specific_site_required"))
  assert_true(plan.contains("\"requires_site\":true"))
  // Name the first available site.
  let marker = "\"available_sites\":[\""
  let start = match plan.find(marker) {
    Some(i) => i + marker.length()
    None => fail("no available sites")
  }
  let end = match plan.exact_view(start~, end=plan.length()).find("\"") {
    Some(i) => start + i
    None => fail("unterminated site")
  }
  let site = plan.exact_view(start~, end~).to_owned()
  let (named, named_plan) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "remove_unreachable_branch",
    "--site", site,
  ])
  assert_eq(named, 0)
  assert_true(named_plan.contains("\"scope\":\"exact_site\""))
  assert_true(!named_plan.contains("specific_site_required"))
  assert_true(named_plan.contains("\"certifies_transformation\":false"))
  let (bad, message) = acceptance_status([
    "obligations",
    "--db",
    dir,
    "--id",
    id,
    "--kind",
    "remove_unreachable_branch",
    "--site",
    site + "x",
  ])
  assert_eq(bad, 2)
  assert_true(message.contains("is not a site"))
  let (wrong_kind, wrong_message) = acceptance_status([
    "obligations", "--db", dir, "--id", id, "--kind", "remove_repeated_condition",
    "--site", site,
  ])
  assert_eq(wrong_kind, 2)
  assert_true(wrong_message.contains("--site applies only"))
}

///|
// oracle: A
// The budget is the exact UTF-8 + LF size of the final document: one byte
// short refuses the whole plan, the exact size prints it.
test "obligations: the output budget is exact and all-or-nothing" {
  let (dir, id) = obligation_fixture("obligations-budget", "stable_condition")
  let args = [
    "obligations", "--db", dir, "--id", id, "--kind", "remove_repeated_condition",
  ]
  let (status, plan) = acceptance_status(args)
  assert_eq(status, 0)
  let size = compact_cli_bytes(plan)
  let (short, refused) = acceptance_status(
    args + ["--max-output-bytes", (size - 1).to_string()],
  )
  assert_eq(short, 2)
  assert_true(!refused.contains("rille.obligations/1"))
  let (exact, printed) = acceptance_status(
    args + ["--max-output-bytes", size.to_string()],
  )
  assert_eq(exact, 0)
  assert_eq(printed, plan)
}
