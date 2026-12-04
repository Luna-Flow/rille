// The obligation table and the admission rules. An obligation is proven only
// by a record that states its proposition about its exact subject, under a
// program model of this analysis; an obligation no record states is
// `missing`; a proposal-dependent one is `unknown` with
// `proposal_scope_missing`; and no aggregate certifies a transformation.

///|
/// The one declaration every test site belongs to.
let ob_declaration : @inventory.DeclarationId = @inventory.DeclarationId::new(
  package_path="p",
  file="p/f.mbt",
  kind=Free,
  owner="",
  name="f",
  start_line=1,
  start_col=1,
)

///|
/// A program model identity in the canonical `model-identity/v1` encoding.
fn ob_model_id(
  snapshot~ : String = "snap",
  target~ : String = "native",
  kind~ : String = "immutable_bool_parameters",
  version~ : String = "semantic-local/4",
  declaration~ : String = ob_declaration.model_declaration(),
  budget~ : Int32 = 1000000,
) -> String {
  let identity : @reason.ModelIdentity = Program(
    source_snapshot_id=snapshot,
    target~,
    declaration~,
    kind~,
    semantic_version=version,
    max_variables=12,
    evaluation_budget=budget,
    assumptions=ob_assumptions,
    binding_domain=[
      @reason.BindingDescriptor::new(
        name="a#0",
        function_ordinal=0,
        binder_ordinal=0,
      ),
    ],
  )
  identity.text()
}

///|
let ob_assumptions : Array[String] = [
  "the parameters are immutable Bool values",
]

///|
fn ob_site(path : String) -> @dataset.SiteRef {
  @dataset.SiteRef::new(
    function_package="p",
    function_name="f",
    path~,
    declaration=Some(ob_declaration),
  )
}

///|
let ob_sites : Array[@dataset.SiteRef] = [ob_site("if0"), ob_site("if1")]

///|
fn ob_subject(
  scope : @dataset.SubjectScope,
  sites : Array[@dataset.SiteRef],
  snapshot~ : String = "snap",
  path~ : @dataset.PathSubject? = None,
) -> @dataset.EvidenceSubject {
  @dataset.EvidenceSubject::new(
    scope~,
    sites~,
    source_snapshot=snapshot,
    target="native",
    path~,
  )
}

///|
fn ob_path() -> @dataset.PathSubject? {
  Some(
    @dataset.PathSubject::new(formula=Some("(true && !a#0)"), provenance=[
      "root", "c0@2:3:-",
    ]),
  )
}

///|
/// One record. `subject` defaults to all sites; the model kind and model
/// assumptions follow `model`.
fn ob_record(
  id : String,
  proposition : String,
  judgment : String,
  necessary : Bool,
  model : String?,
  subject~ : @dataset.EvidenceSubject? = Some(ob_subject(AllSites, ob_sites)),
  assumptions~ : Array[String] = ob_assumptions,
  counterexample~ : Array[(String, Bool)]? = None,
) -> @dataset.CandidateEvidence {
  @dataset.CandidateEvidence::new(
    id~,
    proposition~,
    judgment~,
    necessary~,
    verification_method="test",
    detail="a test record",
    model_id=model,
    model_identity=match model {
      Some(text) => @reason.ModelIdentity::parse(text)
      None => None
    },
    subject~,
    model_kind=model.map(_ => "immutable_bool_parameters"),
    model_assumptions=if model is Some(_) { ob_assumptions } else { [] },
    assumptions~,
    counterexample~,
  )
}

///|
fn ob_proof(id : String) -> @dataset.CandidateEvidence {
  ob_record(id, "predicate_equivalence", "proven", true, Some(ob_model_id()))
}

///|
fn ob_refutation(id : String) -> @dataset.CandidateEvidence {
  ob_record(
    id,
    "predicate_equivalence",
    "refuted",
    true,
    Some(ob_model_id()),
    subject=Some(ob_subject(SitePair, ob_sites)),
    counterexample=Some([("a#0", true)]),
  )
}

///|
fn ob_candidate(rule : String) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string("cand-0000")
  m["rule"] = Json::string(rule)
  m["summary"] = Json::string("a summary")
  m["sites"] = Json::array(
    ob_sites.map(site => {
      let s : Map[String, Json] = Map([])
      s["site"] = Json::string(site.text())
      Json::object(s)
    }),
  )
  Json::object(m)
}

///|
fn ob_plan(
  kind : RewriteKind,
  records : Array[@dataset.CandidateEvidence],
  semantic_version~ : String = "semantic-local/4",
  site~ : String? = None,
  rule~ : String? = None,
) -> Json raise ObligationError {
  plan_records(
    kind~,
    candidate=ob_candidate(rule.unwrap_or(kind.rules()[0])),
    records~,
    dataset="dataset-x",
    semantic_version~,
    source_snapshot="snap",
    target="native",
    site~,
  )
}

///|
/// The message a refused plan gives, or "no error".
fn ob_error(kind : RewriteKind, rule : String) -> String {
  let document = ob_plan(kind, [], rule=Some(rule)) catch { e => return "\{e}" }
  ignore(document)
  "no error"
}

///|
/// The compact text of a plan, or the message that refused it.
fn ob_text(
  kind : RewriteKind,
  records : Array[@dataset.CandidateEvidence],
  semantic_version~ : String = "semantic-local/4",
  site~ : String? = None,
) -> String {
  let document = ob_plan(kind, records, semantic_version~, site~) catch {
    e => return "refused: \{e}"
  }
  document.stringify()
}

///|
/// The status of the plan row `key`.
fn ob_row_status(text : String, kind : RewriteKind, key : String) -> String {
  let document = @dataset.parse_json(text) catch { _ => return "unparsed" }
  let wanted = Json::string(kind.name() + "." + key)
  match document {
    Json::Object(map) =>
      match map.get("obligations") {
        Some(Json::Array(rows)) =>
          for row in rows {
            match row {
              Json::Object(r) =>
                if r.get("obligation") == Some(wanted) {
                  match r.get("status") {
                    Some(Json::String(status)) => return status
                    _ => return "no status"
                  }
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  "no row"
}

///|
test "the table enumerates seven kinds with their exact ordered rows" {
  assert_eq(RewriteKind::names(), [
    "remove_repeated_condition", "hoist_condition", "merge_branches", "extract_function",
    "fuse_loops", "cache_value", "remove_unreachable_branch",
  ])
  let rows = (kind : RewriteKind) => kind.obligations().map(o => o.key())
  assert_eq(rows(RemoveRepeatedCondition), [
    "predicate_equivalence", "path_execution_preserved", "value_stability_interval",
    "evaluation_effects_preserved", "evaluation_order_preserved",
  ])
  assert_eq(rows(HoistCondition), [
    "target_path_coverage", "evaluation_frequency_preserved", "evaluation_order_preserved",
    "value_stability_interval", "evaluation_effects_preserved", "control_exits_preserved",
  ])
  assert_eq(rows(MergeBranches), [
    "branch_path_relation", "binding_argument_equivalence", "observable_effects_preserved",
    "evaluation_order_preserved", "result_equivalence", "control_exits_preserved",
  ])
  assert_eq(rows(ExtractFunction), [
    "free_captured_bindings_preserved", "ownership_aliasing_preserved", "control_exits_preserved",
    "raise_effect_propagation_preserved", "evaluation_order_preserved",
  ])
  assert_eq(rows(FuseLoops), [
    "iteration_domain_equivalence", "dependency_alias_freedom", "control_exits_preserved",
    "exception_behavior_preserved", "observable_order_preserved",
  ])
  assert_eq(rows(CacheValue), [
    "referential_transparency", "value_stability_interval", "lifetime_ownership_preserved",
    "evaluation_frequency_preserved", "memory_cost_contract",
  ])
  assert_eq(rows(RemoveUnreachableBranch), [
    "path_unsatisfiable", "reachable_behavior_preserved", "reachable_effects_preserved",
    "domain_coverage",
  ])
  for kind in rewrite_kinds() {
    for obligation in kind.obligations() {
      assert_eq(
        ObligationKind::parse(obligation.key()),
        Some(obligation.kind()),
      )
      assert_false(obligation.requires() == "")
      assert_false(obligation.oracle() == "")
    }
  }
  assert_eq(obligation_kinds().length(), 26)
  // Only two rows name an analyzer proposition.
  let named = rewrite_kinds().map(kind => {
    kind.obligations().filter(o => o.proposition() != "").length()
  })
  assert_eq(named, [1, 0, 0, 0, 0, 0, 1])
}

///|
test "aliases map to the canonical kind only; no fuzzy parse" {
  assert_true(
    RewriteKind::alias_of("merge_repeated_condition")
    is Some(RemoveRepeatedCondition),
  )
  assert_true(
    RewriteKind::alias_of("merge_similar_branches") is Some(MergeBranches),
  )
  assert_true(RewriteKind::alias_of("merge_similar_loops") is Some(FuseLoops))
  assert_true(RewriteKind::parse("merge_repeated_condition") is None)
  assert_true(RewriteKind::parse("Remove_Repeated_Condition") is None)
  assert_true(RewriteKind::parse("remove_repeated") is None)
  assert_true(RewriteKind::alias_of("hoist") is None)
}

///|
test "a rule maps to the kinds that apply and a metric to none" {
  let names = RewriteKind::for_rule("structural/repeated_condition_text").map(kind => {
    kind.name()
  })
  assert_eq(names, [
    "remove_repeated_condition", "hoist_condition", "cache_value", "remove_unreachable_branch",
  ])
  let loops = RewriteKind::for_rule("structural/similar_loop_shape").map(kind => {
    kind.name()
  })
  assert_eq(loops, ["extract_function", "fuse_loops"])
  let nesting = RewriteKind::for_rule("structural/deep_nesting").map(kind => {
    kind.name()
  })
  assert_eq(nesting, ["remove_unreachable_branch"])
  assert_eq(RewriteKind::for_rule("structural/decision_density").length(), 0)
  let metric = ob_error(RemoveRepeatedCondition, "structural/decision_density")
  assert_true(metric.contains("is a metric and names no rewrite"))
  let shape = ob_error(
    RemoveRepeatedCondition,
    "structural/similar_branch_shape",
  )
  assert_true(
    shape.contains("does not apply to rule structural/similar_branch_shape"),
  )
}

///|
test "a typed, modelled, all-site proof discharges the global predicate; nothing less does" {
  let ok = ob_text(RemoveRepeatedCondition, [ob_proof("ev-1")])
  assert_eq(
    ob_row_status(ok, RemoveRepeatedCondition, "predicate_equivalence"),
    "proven",
  )
  // No subject (an older dataset): an observation, not a scoped proof.
  let old = ob_record(
    "ev-2",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id()),
    subject=None,
  )
  let text = ob_text(RemoveRepeatedCondition, [old])
  assert_eq(
    ob_row_status(text, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
  assert_true(text.contains("no typed subject"))
  // No model: a syntactic observation.
  let modelless = ob_record(
    "ev-3",
    "predicate_equivalence",
    "proven",
    true,
    None,
  )
  assert_true(
    ob_text(RemoveRepeatedCondition, [modelless]).contains("states no model"),
  )
  // A model of another snapshot, target or kind, or an abstract text.
  for
    model in [
      ob_model_id(snapshot="other"),
      ob_model_id(target="js"),
      ob_model_id(kind="other_kind"),
      "model-x",
    ] {
    let foreign = ob_record(
      "ev-4",
      "predicate_equivalence",
      "proven",
      true,
      Some(model),
    )
    let t = ob_text(RemoveRepeatedCondition, [foreign])
    assert_eq(
      ob_row_status(t, RemoveRepeatedCondition, "predicate_equivalence"),
      "unknown",
    )
  }
  // Assumptions that are not exactly the model's.
  let assumed = ob_record(
    "ev-5",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id()),
    assumptions=["something else"],
  )
  assert_true(
    ob_text(RemoveRepeatedCondition, [assumed]).contains(
      "incompatible_assumptions",
    ),
  )
  // A proof about a pair is not a universal over every site.
  let pair = ob_record(
    "ev-6",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id()),
    subject=Some(ob_subject(SitePair, ob_sites)),
  )
  let p = ob_text(RemoveRepeatedCondition, [pair])
  assert_eq(
    ob_row_status(p, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
}

///|
test "a witness pair refutes; conflicts are never resolved by a label" {
  let refuted = ob_text(RemoveRepeatedCondition, [ob_refutation("ev-1")])
  assert_true(refuted.contains("\"status\":\"blocked\""))
  // A refutation without a witness is not one.
  let bare = ob_record(
    "ev-2",
    "predicate_equivalence",
    "refuted",
    true,
    Some(ob_model_id()),
    subject=Some(ob_subject(SitePair, ob_sites)),
  )
  let b = ob_text(RemoveRepeatedCondition, [bare])
  assert_eq(
    ob_row_status(b, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
  // A proof and a witness: the witness wins, and the conflict is named.
  for
    records in [
      [ob_proof("p"), ob_refutation("r")],
      [ob_refutation("r"), ob_proof("p")],
    ] {
    let t = ob_text(RemoveRepeatedCondition, records)
    assert_true(t.contains("\"status\":\"blocked\""))
    assert_true(t.contains("conflict"))
  }
  // Two proofs under different models never combine.
  let other = ob_record(
    "ev-3",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id(budget=999)),
  )
  let two = ob_text(RemoveRepeatedCondition, [ob_proof("ev-1"), other])
  assert_eq(
    ob_row_status(two, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
  // A proof next to an undecided record about the same subject.
  let undecided = ob_record(
    "ev-4",
    "predicate_equivalence",
    "unknown",
    true,
    None,
  )
  let mixed = ob_text(RemoveRepeatedCondition, [ob_proof("ev-1"), undecided])
  assert_eq(
    ob_row_status(mixed, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
}

///|
test "legacy and unknown semantic models cannot discharge the global predicate" {
  for
    version in ["semantic-local/2", "semantic-local/3", "", "semantic-local/9"] {
    let text = ob_text(
      RemoveRepeatedCondition,
      [ob_proof("ev-1")],
      semantic_version=version,
    )
    assert_eq(
      ob_row_status(text, RemoveRepeatedCondition, "predicate_equivalence"),
      "unknown",
    )
    assert_true(!text.contains("\"status\":\"obligations_met\""))
  }
  assert_true(
    ob_text(
      RemoveRepeatedCondition,
      [ob_proof("ev-1")],
      semantic_version="semantic-local/2",
    ).contains("legacy_path_qualified_semantics"),
  )
  assert_true(
    ob_text(
      RemoveRepeatedCondition,
      [ob_proof("ev-1")],
      semantic_version="semantic-local/3",
    ).contains("legacy_incomplete_site_quantification"),
  )
  // A record whose own model names a legacy version is refused too.
  let legacy_model = ob_record(
    "ev-2",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id(version="semantic-local/3")),
  )
  let t = ob_text(RemoveRepeatedCondition, [legacy_model])
  assert_eq(
    ob_row_status(t, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
}

///|
fn ob_unsat(
  site : @dataset.SiteRef,
  judgment : String,
) -> @dataset.CandidateEvidence {
  ob_record(
    "ev-" + site.path + judgment,
    "path_unsatisfiable",
    judgment,
    false,
    Some(ob_model_id()),
    subject=Some(ob_subject(ExactSite, [site], path=ob_path())),
    counterexample=if judgment == "refuted" {
      Some([("a#0", true)])
    } else {
      None
    },
  )
}

///|
test "an exact-site obligation needs one named site and that site's record" {
  let records = [
    ob_unsat(ob_sites[0], "proven"),
    ob_unsat(ob_sites[1], "refuted"),
  ]
  // No site: specific_site_required, never a per-site proof applied to all.
  let none = ob_text(RemoveUnreachableBranch, records)
  assert_eq(
    ob_row_status(none, RemoveUnreachableBranch, "path_unsatisfiable"),
    "unknown",
  )
  assert_true(none.contains("specific_site_required"))
  assert_true(none.contains("\"available_sites\""))
  // The named site decides, and only its own record applies.
  let first = ob_text(
    RemoveUnreachableBranch,
    records,
    site=Some(ob_sites[0].text()),
  )
  assert_eq(
    ob_row_status(first, RemoveUnreachableBranch, "path_unsatisfiable"),
    "proven",
  )
  let second = ob_text(
    RemoveUnreachableBranch,
    records,
    site=Some(ob_sites[1].text()),
  )
  assert_eq(
    ob_row_status(second, RemoveUnreachableBranch, "path_unsatisfiable"),
    "refuted",
  )
  // An unsatisfiable path is not a rewrite proof: the other rows stay open.
  assert_true(first.contains("\"status\":\"incomplete\""))
  // A record for another site does not apply: missing for this site.
  let only_first = ob_text(
    RemoveUnreachableBranch,
    [ob_unsat(ob_sites[0], "proven")],
    site=Some(ob_sites[1].text()),
  )
  assert_eq(
    ob_row_status(only_first, RemoveUnreachableBranch, "path_unsatisfiable"),
    "missing",
  )
  // A candidate-wide record never discharges an exact-site obligation.
  let wide = ob_record(
    "ev-w",
    "path_unsatisfiable",
    "proven",
    false,
    Some(ob_model_id()),
  )
  let w = ob_text(
    RemoveUnreachableBranch,
    [wide],
    site=Some(ob_sites[0].text()),
  )
  assert_true(
    ob_row_status(w, RemoveUnreachableBranch, "path_unsatisfiable") != "proven",
  )
  // An unknown site, or a site for a kind without exact-site rows, is refused.
  assert_true(
    ob_text(RemoveUnreachableBranch, records, site=Some("p::f#if9")).has_prefix(
      "refused: --site p::f#if9 is not a site",
    ),
  )
  assert_true(
    ob_text(RemoveRepeatedCondition, records, site=Some(ob_sites[0].text())).has_prefix(
      "refused: --site applies only",
    ),
  )
}

///|
test "proposal-dependent rows are unknown and table-only rows are missing" {
  let text = ob_text(RemoveRepeatedCondition, [ob_proof("ev-1")])
  assert_eq(
    ob_row_status(text, RemoveRepeatedCondition, "path_execution_preserved"),
    "missing",
  )
  assert_eq(
    ob_row_status(text, RemoveRepeatedCondition, "value_stability_interval"),
    "unknown",
  )
  assert_eq(
    ob_row_status(text, RemoveRepeatedCondition, "evaluation_order_preserved"),
    "unknown",
  )
  assert_true(text.contains("proposal_scope_missing"))
  assert_true(text.contains("\"proven\":1"))
  assert_true(text.contains("\"missing\":2"))
  assert_true(text.contains("\"unknown\":2"))
  assert_true(text.contains("\"status\":\"incomplete\""))
  // Every kind's plan without records is incomplete, with every row present.
  for kind in rewrite_kinds() {
    let t = ob_text(kind, [])
    assert_true(t.contains("\"status\":\"incomplete\""))
    assert_true(t.contains("\"total\":\{kind.obligations().length()}"))
  }
}

///|
test "a plan never certifies a rewrite" {
  for kind in rewrite_kinds() {
    let text = ob_text(kind, [ob_proof("ev-1")])
    assert_true(text.contains("\"certifies_transformation\":false"))
    assert_true(
      text.contains("\"transformation_correctness\":{\"judgment\":\"unknown\""),
    )
    assert_true(!text.contains("\"status\":\"obligations_met\""))
    // An empty evidence set is never a proof: every row is still reported.
    let empty = ob_text(kind, [])
    assert_true(empty.contains("\"status\":\"incomplete\""))
    assert_true(empty.contains("\"proven\":0"))
    assert_true(!empty.contains("\"status\":\"obligations_met\""))
  }
}

///|
test "a necessary record the table does not plan keeps the plan open" {
  let records = [
    ob_proof("ev-0"),
    ob_record("ev-1", "behavior_equivalence", "unknown", true, None),
  ]
  let text = ob_text(RemoveRepeatedCondition, records)
  assert_true(text.contains("\"necessary_not_planned\":{\"count\":1"))
  assert_true(text.contains("\"proposition\":\"behavior_equivalence\""))
  assert_true(text.contains("\"status\":\"incomplete\""))
  // A refuted unplanned necessary record is listed and keeps the plan open;
  // its relevance to this rewrite is not decided by a label.
  let refuted = ob_text(RemoveRepeatedCondition, [
    ob_record("ev-2", "behavior_equivalence", "refuted", true, None),
  ])
  assert_true(refuted.contains("\"necessary_not_planned\":{\"count\":1"))
  assert_true(refuted.contains("\"status\":\"incomplete\""))
  // Observations are listed; a refuted reaching definition is a conservative
  // blocker for a reuse kind, not a refutation of a row.
  let observed = ob_text(RemoveRepeatedCondition, [
    ob_record("ev-3", "same_reaching_definition", "refuted", false, None),
    ob_record("ev-4", "same_condition_text", "proven", false, None),
  ])
  assert_true(observed.contains("\"role\":\"conservative_blocker\""))
  assert_true(observed.contains("\"observations\":{\"count\":2"))
  assert_true(!observed.contains("\"status\":\"blocked\""))
  // same_condition_text never stands in for a semantic row.
  assert_eq(
    ob_row_status(observed, RemoveRepeatedCondition, "predicate_equivalence"),
    "missing",
  )
}

///|
test "a shared model is written once with its kind and assumptions" {
  let text = ob_text(RemoveRepeatedCondition, [
    ob_proof("ev-1"),
    ob_proof("ev-2"),
  ])
  assert_eq(text.split(ob_model_id()).collect().length(), 2)
  assert_true(text.contains("\"kind\":\"immutable_bool_parameters\""))
  assert_true(text.contains("\"model\":0"))
  assert_true(text.contains("\"scope\":\"all_sites\""))
}

///|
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
  let unbudgeted = check_budget(document, None) catch { e => fail("\{e}") }
  assert_eq(unbudgeted.stringify(), printed)
}

///|
test "a model proves only about the sites of its own declaration" {
  let other = @inventory.DeclarationId::new(
    package_path="p",
    file="p/f.mbt",
    kind=Free,
    owner="",
    name="g",
    start_line=9,
    start_col=1,
  )
  // The same snapshot, target, kind and Boolean domain, another function.
  let foreign = ob_record(
    "ev-foreign",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id(declaration=other.model_declaration())),
  )
  let f = ob_text(RemoveRepeatedCondition, [foreign])
  assert_eq(
    ob_row_status(f, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
  assert_true(f.contains("foreign_declaration"))
  // A universal whose second site belongs to the other function.
  let mixed_sites = [
    ob_site("if0"),
    @dataset.SiteRef::new(
      function_package="p",
      function_name="g",
      path="if0",
      declaration=Some(other),
    ),
  ]
  let mixed = ob_record(
    "ev-mixed",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id()),
    subject=Some(ob_subject(AllSites, mixed_sites)),
  )
  assert_true(
    ob_text(RemoveRepeatedCondition, [mixed]).contains("foreign_declaration"),
  )
  // A witness pair with one member of the other function.
  let pair = ob_record(
    "ev-pair",
    "predicate_equivalence",
    "refuted",
    true,
    Some(ob_model_id()),
    subject=Some(ob_subject(SitePair, mixed_sites)),
    counterexample=Some([("a#0", true)]),
  )
  let p = ob_text(RemoveRepeatedCondition, [pair])
  assert_eq(
    ob_row_status(p, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
  // A site without a resolved declaration has no model at all.
  let unresolved_sites = [
    ob_site("if0"),
    @dataset.SiteRef::new(
      function_package="p",
      function_name="f",
      path="if1",
      declaration=None,
    ),
  ]
  let unresolved = ob_record(
    "ev-unresolved",
    "predicate_equivalence",
    "proven",
    true,
    Some(ob_model_id()),
    subject=Some(ob_subject(AllSites, unresolved_sites)),
  )
  assert_true(
    ob_text(RemoveRepeatedCondition, [unresolved]).contains(
      "unresolved_declaration",
    ),
  )
}

///|
test "an abstract model is a valid identity but never program evidence" {
  let identity : @reason.ModelIdentity = Abstract(
    namespace_name="test",
    kind="immutable_bool_parameters",
    max_variables=12,
    evaluation_budget=1000000,
    assumptions=ob_assumptions,
    binding_domain=[],
  )
  assert_true(@reason.ModelIdentity::parse(identity.text()) is Some(_))
  let record = ob_record(
    "ev-abstract",
    "predicate_equivalence",
    "proven",
    true,
    Some(identity.text()),
  )
  let t = ob_text(RemoveRepeatedCondition, [record])
  assert_eq(
    ob_row_status(t, RemoveRepeatedCondition, "predicate_equivalence"),
    "unknown",
  )
  assert_true(t.contains("abstract_model"))
}

///|
test "a --site that names two exact sites is refused, never the first" {
  // Two sites with one displayed key and different owning declarations.
  let site = (declaration : String) => {
    let s : Map[String, Json] = Map([])
    s["site"] = Json::string("p::T::f#if0")
    s["declaration"] = Json::string(declaration)
    Json::object(s)
  }
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string("cand-0000")
  m["rule"] = Json::string(RemoveUnreachableBranch.rules()[0])
  m["summary"] = Json::string("a summary")
  m["sites"] = Json::array([
    site("p:src/p/a.mbt:5:1 T::f"),
    site("p:src/p/a.mbt:8:1 T::f"),
  ])
  let refused = try
    plan_records(
      kind=RemoveUnreachableBranch,
      candidate=Json::object(m),
      records=[],
      dataset="dataset-x",
      semantic_version="semantic-local/4",
      source_snapshot="snap",
      target="native",
      site=Some("p::T::f#if0"),
    )
  catch {
    e => "\{e}"
  } noraise {
    _ => "planned"
  }
  inspect(
    refused,
    content="--site p::T::f#if0 names more than one exact site of candidate cand-0000",
  )
}
