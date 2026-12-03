// The shared interpretation of one validated record, independent of any
// consumer.

///|
let adm_declaration : @inventory.DeclarationId = @inventory.DeclarationId::new(
  package_path="p",
  file="p/f.mbt",
  kind=Free,
  owner="",
  name="f",
  start_line=1,
  start_col=1,
)

///|
let adm_assumptions : Array[String] = [
  "the parameters are immutable Bool values",
]

///|
fn adm_identity(
  version~ : String = "semantic-local/4",
  declaration~ : String = adm_declaration.model_declaration(),
  kind~ : String = boolean_program_model_kind,
) -> @reason.ModelIdentity {
  Program(
    source_snapshot_id="snap",
    target="native",
    declaration~,
    kind~,
    semantic_version=version,
    max_variables=12,
    evaluation_budget=1000000,
    assumptions=adm_assumptions,
    binding_domain=[
      @reason.BindingDescriptor::new(
        name="a#0",
        function_ordinal=0,
        binder_ordinal=0,
      ),
    ],
  )
}

///|
fn adm_site(
  path : String,
  declaration~ : @inventory.DeclarationId? = Some(adm_declaration),
) -> SiteRef {
  SiteRef::new(function_package="p", function_name="f", path~, declaration~)
}

///|
fn adm_evidence(
  proposition~ : String = "predicate_equivalence",
  judgment~ : String = "proven",
  identity~ : @reason.ModelIdentity? = Some(adm_identity()),
  sites~ : Array[SiteRef] = [adm_site("if0"), adm_site("if1")],
  subject~ : Bool = true,
  assumptions~ : Array[String] = adm_assumptions,
  counterexample~ : Array[(String, Bool)]? = if judgment == "refuted" {
    Some([("a#0", true)])
  } else {
    None
  },
  scope? : SubjectScope,
  path? : PathSubject?,
) -> CandidateEvidence {
  // The subject each judgment is stated over: a proof of equivalence over all
  // sites, its refutation over the pair that differs, a path fact over one
  // exact site with its premise.
  let path_fact = proposition != "predicate_equivalence"
  let scope = match scope {
    Some(scope) => scope
    None =>
      if path_fact {
        ExactSite
      } else if judgment == "refuted" {
        SitePair
      } else {
        AllSites
      }
  }
  let path = match path {
    Some(path) => path
    None =>
      if scope == ExactSite {
        Some(PathSubject::new(formula=Some("a#0"), provenance=["root"]))
      } else {
        None
      }
  }
  CandidateEvidence::new(
    id="ev",
    proposition~,
    judgment~,
    necessary=true,
    verification_method="test",
    detail="a test record",
    model_id=identity.map(i => i.text()),
    model_identity=identity,
    subject=if subject {
      Some(
        EvidenceSubject::new(
          scope~,
          sites~,
          source_snapshot="snap",
          target="native",
          path~,
        ),
      )
    } else {
      None
    },
    model_kind=identity.map(i => i.kind()),
    model_assumptions=adm_assumptions,
    assumptions~,
    counterexample~,
  )
}

///|
fn adm_interpret(
  record : CandidateEvidence,
  version~ : String = "semantic-local/4",
) -> EvidenceInterpretation {
  interpret_evidence(record, semantic_version=version)
}

///|
test "a current Boolean judgment is admitted as it stands" {
  for judgment in ["proven", "refuted"] {
    let i = adm_interpret(adm_evidence(judgment~))
    assert_eq(i.admission(), CurrentSemantic)
    assert_eq(i.effective_judgment(), judgment)
    assert_true(i.admissible())
  }
}

///|
test "withdrawn and unrecognized models keep their raw judgment only" {
  for
    case in [
      ("semantic-local/2", "withdrawn_semantic_model"),
      ("semantic-local/3", "withdrawn_semantic_model"),
      ("semantic-local/1", "unrecognized_semantic_model"),
      ("semantic-local/9", "unrecognized_semantic_model"),
    ] {
    let (version, reason) = case
    for judgment in ["proven", "refuted"] {
      // The dataset's version and the model's own version both count.
      for
        i in [
          adm_interpret(adm_evidence(judgment~), version~),
          adm_interpret(
            adm_evidence(judgment~, identity=Some(adm_identity(version~))),
          ),
        ] {
        assert_eq(i.admission(), Historical)
        assert_eq(i.raw_judgment(), judgment)
        assert_eq(i.effective_judgment(), "unknown")
        assert_eq(i.reason(), reason)
        assert_false(i.admissible())
      }
    }
  }
}

///|
test "structural observations keep their own judgment, even in an old dataset" {
  let i = adm_interpret(
    adm_evidence(proposition="same_condition_text"),
    version="semantic-local/2",
  )
  assert_eq(i.admission(), Structural)
  assert_eq(i.effective_judgment(), "proven")
  assert_true(i.admissible())
}

///|
test "unknown, unmodelled, abstract, foreign and unresolved records are never decisive" {
  let other = @inventory.DeclarationId::new(
    package_path="p",
    file="p/f.mbt",
    kind=Free,
    owner="",
    name="g",
    start_line=9,
    start_col=1,
  )
  let abstract_ : @reason.ModelIdentity = Abstract(
    namespace_name="test",
    kind=boolean_program_model_kind,
    max_variables=12,
    evaluation_budget=1000000,
    assumptions=adm_assumptions,
    binding_domain=[],
  )
  let cases = [
    (adm_evidence(judgment="unknown"), Undecided, "undecided"),
    (adm_evidence(identity=None), Rejected, "no_model"),
    (adm_evidence(identity=Some(abstract_)), Rejected, "abstract_model"),
    (
      adm_evidence(identity=Some(adm_identity(kind="other"))),
      Rejected,
      "unsupported_model_kind",
    ),
    (
      adm_evidence(assumptions=["something else"]),
      Rejected,
      "incompatible_assumptions",
    ),
    (adm_evidence(subject=false), Rejected, "no_typed_subject"),
    (
      adm_evidence(
        identity=Some(adm_identity(declaration=other.model_declaration())),
      ),
      Rejected,
      "foreign_declaration",
    ),
    (
      adm_evidence(sites=[
        adm_site("if0"),
        adm_site("g", declaration=Some(other)),
      ]),
      Rejected,
      "foreign_declaration",
    ),
    (
      adm_evidence(sites=[adm_site("if0"), adm_site("if1", declaration=None)]),
      Rejected,
      "unresolved_declaration",
    ),
  ]
  for case in cases {
    let (record, admission, reason) = case
    let i = adm_interpret(record)
    assert_eq(i.admission(), admission, msg=reason)
    assert_eq(i.reason(), reason)
    assert_eq(i.effective_judgment(), "unknown")
    assert_false(i.admissible())
  }
}

///|
fn adm_domain(names : Array[String]) -> @reason.ModelIdentity {
  Program(
    source_snapshot_id="snap",
    target="native",
    declaration=adm_declaration.model_declaration(),
    kind=boolean_program_model_kind,
    semantic_version="semantic-local/4",
    max_variables=12,
    evaluation_budget=1000000,
    assumptions=adm_assumptions,
    binding_domain=names.mapi((i, name) => {
      @reason.BindingDescriptor::new(
        name~,
        function_ordinal=0,
        binder_ordinal=i,
      )
    }),
  )
}

///|
test "a witness is a complete valuation of exactly the model's domain" {
  let empty = adm_domain([])
  let two = adm_domain(["a#0", "b#1"])
  // Accepted: the empty valuation of the empty domain, a complete one.
  assert_eq(valid_witness(empty, Some([])), Ok(()))
  assert_eq(valid_witness(two, Some([("b#1", false), ("a#0", true)])), Ok(()))
  // Refused, never inferred from an array length.
  let refused = [
    (empty, None),
    (two, None),
    (two, Some([])),
    (two, Some([("a#0", true)])),
    (two, Some([("a#0", true), ("a#0", false), ("b#1", true)])),
    (two, Some([("a#0", true), ("b#1", true), ("c#2", true)])),
    (empty, Some([("a#0", true)])),
  ]
  for case in refused {
    let (identity, witness) = case
    assert_true(valid_witness(identity, witness) is Err(_))
  }
}

///|
test "a refutation without a complete witness is not admitted" {
  for
    witness in [
      None,
      Some([]),
      Some([("b#0", true)]),
      Some([("a#0", true), ("a#0", true)]),
    ] {
    let i = interpret_evidence(
      adm_evidence(judgment="refuted", counterexample=witness),
      semantic_version="semantic-local/4",
    )
    assert_eq(i.admission(), Rejected)
    assert_eq(i.reason(), "invalid_witness")
    assert_eq(i.effective_judgment(), "unknown")
  }
  // The empty valuation of an empty domain is a witness.
  let record = CandidateEvidence::new(
    id="ev",
    proposition="predicate_equivalence",
    judgment="refuted",
    necessary=true,
    verification_method="test",
    detail="a test record",
    model_id=Some(adm_domain([]).text()),
    model_identity=Some(adm_domain([])),
    subject=Some(
      EvidenceSubject::new(
        scope=SitePair,
        sites=[adm_site("if0"), adm_site("if1")],
        source_snapshot="snap",
        target="native",
        path=None,
      ),
    ),
    model_kind=Some(boolean_program_model_kind),
    model_assumptions=adm_assumptions,
    assumptions=adm_assumptions,
    counterexample=Some([]),
  )
  let i = interpret_evidence(record, semantic_version="semantic-local/4")
  assert_eq(i.admission(), CurrentSemantic)
  assert_eq(i.effective_judgment(), "refuted")
}

///|
test "a judgment is admitted only over the subject its proposition takes" {
  let premise = Some(PathSubject::new(formula=Some("a#0"), provenance=["root"]))
  let rejected = [
    ("proven equivalence over a pair", adm_evidence(scope=SitePair)),
    (
      "refuted equivalence over all sites",
      adm_evidence(judgment="refuted", scope=AllSites),
    ),
    ("proven equivalence over one site", adm_evidence(sites=[adm_site("if0")])),
    (
      "path fact over all sites",
      adm_evidence(
        proposition="path_implies_condition",
        scope=AllSites,
        path=None,
      ),
    ),
    (
      "path fact without an available premise",
      adm_evidence(
        proposition="path_unsatisfiable",
        sites=[adm_site("if0")],
        path=Some(PathSubject::new(formula=None, provenance=[])),
      ),
    ),
  ]
  for case in rejected {
    let (what, record) = case
    let i = adm_interpret(record)
    assert_eq(i.admission(), Rejected, msg=what)
    assert_eq(i.reason(), "incompatible_proposition_subject", msg=what)
    assert_eq(i.raw_judgment(), record.judgment, msg=what)
    assert_eq(i.effective_judgment(), "unknown", msg=what)
    assert_false(i.admissible(), msg=what)
  }
  let accepted = [
    ("proof over all sites", adm_evidence()),
    ("refutation over a pair", adm_evidence(judgment="refuted")),
    (
      "path fact over one exact site",
      adm_evidence(
        proposition="path_implies_negation",
        judgment="refuted",
        sites=[adm_site("if0")],
        path=premise,
      ),
    ),
    (
      "proven path fact over one exact site",
      adm_evidence(
        proposition="path_implies_condition",
        sites=[adm_site("if1")],
        path=premise,
      ),
    ),
  ]
  for case in accepted {
    let (what, record) = case
    let i = adm_interpret(record)
    assert_eq(i.admission(), CurrentSemantic, msg=what)
    assert_eq(i.effective_judgment(), record.judgment, msg=what)
  }
}

///|
/// The subject each current Boolean judgment is admitted over:
/// (proposition, judgment, subject scope, number of sites, path premise).
/// The documentation's admission table is checked against these rows by the
/// documentation fact checker, and the test below checks them against
/// `interpret_evidence` over every combination: a row admits exactly the
/// records it describes, and no record outside the rows is admitted.
let admission_contract : Array[(String, String, String, String, String)] = [
  (
    "predicate_equivalence", "proven", "all_sites", "at least two", "not required",
  ),
  (
    "predicate_equivalence", "refuted", "site_pair", "exactly two", "not required",
  ),
  ("path_unsatisfiable", "proven", "exact_site", "exactly one", "available"),
  ("path_unsatisfiable", "refuted", "exact_site", "exactly one", "available"),
  ("path_implies_condition", "proven", "exact_site", "exactly one", "available"),
  (
    "path_implies_condition", "refuted", "exact_site", "exactly one", "available",
  ),
  ("path_implies_negation", "proven", "exact_site", "exactly one", "available"),
  ("path_implies_negation", "refuted", "exact_site", "exactly one", "available"),
]

///|
/// What each admission lets a consumer act on: the raw judgment, or
/// `unknown`.
let admission_effects : Array[(String, String)] = [
  ("current_semantic_evidence", "raw"),
  ("structural_observation", "raw"),
  ("historical_observation", "unknown"),
  ("undecided_evidence", "unknown"),
  ("rejected_semantic_evidence", "unknown"),
]

///|
fn adm_count_holds(text : String, n : Int32) -> Bool {
  match text {
    "exactly one" => n == 1
    "exactly two" => n == 2
    "at least two" => n >= 2
    _ => false
  }
}

///|
test "the admission contract is exactly what interpret_evidence admits" {
  let premise = Some(PathSubject::new(formula=Some("a#0"), provenance=["root"]))
  let no_premise = Some(PathSubject::new(formula=None, provenance=[]))
  let mut admitted = 0
  for proposition in boolean_semantic_propositions {
    for judgment in ["proven", "refuted"] {
      for scope in [AllSites, SitePair, ExactSite] {
        for n in 1..<=4 {
          for available in [true, false] {
            let sites : Array[SiteRef] = []
            for i in 0..<n {
              sites.push(adm_site("if\{i}"))
            }
            let record = adm_evidence(
              proposition~,
              judgment~,
              scope~,
              sites~,
              path=if available { premise } else { no_premise },
            )
            let current = adm_interpret(record).admission() == CurrentSemantic
            let described = admission_contract
              .iter()
              .any(row => {
                row.0 == proposition &&
                row.1 == judgment &&
                row.2 == scope.text() &&
                adm_count_holds(row.3, n) &&
                (row.4 == "not required" || available)
              })
            let what = "\{proposition} \{judgment} \{scope.text()} \{n} premise=\{available}"
            assert_eq(current, described, msg=what)
            if current {
              admitted += 1
            }
          }
        }
      }
    }
  }
  // Proof over 2..4 sites and refutation over 2, either premise (8), and six
  // path rows over one site with a premise (6).
  assert_eq(admitted, 14)
}

///|
test "each admission's effective judgment is as documented" {
  let cases = [
    adm_evidence(),
    adm_evidence(proposition="same_condition_text"),
    adm_evidence(identity=Some(adm_identity(version="semantic-local/3"))),
    adm_evidence(judgment="unknown"),
    adm_evidence(subject=false),
  ]
  for record in cases {
    let i = adm_interpret(record)
    let effect = admission_effects
      .iter()
      .find_first(row => row.0 == i.admission().text())
    match effect {
      Some((_, "raw")) =>
        assert_eq(i.effective_judgment(), record.judgment, msg=i.reason())
      Some((_, "unknown")) => {
        assert_eq(i.effective_judgment(), "unknown", msg=i.reason())
        assert_true(record.judgment != "unknown" || i.reason() == "undecided")
      }
      _ => fail("no documented effect for \{i.admission().text()}")
    }
  }
  // Every admission is covered by a case.
  let seen = cases.map(r => adm_interpret(r).admission().text())
  for row in admission_effects {
    assert_true(seen.contains(row.0), msg=row.0)
  }
}
