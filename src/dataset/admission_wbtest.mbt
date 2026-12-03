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
) -> CandidateEvidence {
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
          scope=AllSites,
          sites~,
          source_snapshot="snap",
          target="native",
          path=None,
        ),
      )
    } else {
      None
    },
    model_kind=identity.map(i => i.kind()),
    model_assumptions=adm_assumptions,
    assumptions~,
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
