// What a validated evidence record may be taken to say. The reader decides
// whether a stored record is well formed; this decides whether its judgment is
// current semantic evidence. Every consumer that weighs a machine judgment —
// the rewrite planner, the ledger's analyzer facts, the compact summary — asks
// here, so the policy exists once.
//
// The raw judgment is never rewritten: a historical record keeps it, and only
// its effective judgment is `unknown`.

///|
/// The semantic model versions whose Boolean records are current: exact
/// universals over every candidate site, path facts kept separate.
/// `semantic-local/2` decided global equality under the sites' path premises
/// and `semantic-local/3` could omit unsupported sites from the universal;
/// older and unrecognized versions are not trusted either.
pub let current_semantic_versions : Array[String] = ["semantic-local/4"]

///|
/// The model kind every Boolean semantic record must be decided in.
pub let boolean_program_model_kind : String = "immutable_bool_parameters"

///|
/// The propositions decided in the finite Boolean program model. Every other
/// proposition is a structural or data-flow observation about its own subject.
pub let boolean_semantic_propositions : Array[String] = [
  "predicate_equivalence", "path_unsatisfiable", "path_implies_condition", "path_implies_negation",
]

///|
/// How a record may be used.
#derive(Eq, Debug)
pub(all) enum EvidenceAdmission {
  /// A Boolean semantic judgment of a current model, owned by the record's
  /// sites: its judgment may discharge or contradict.
  CurrentSemantic
  /// A well-formed Boolean semantic record of a withdrawn or unrecognized
  /// model: readable, never decisive.
  Historical
  /// A structural or data-flow observation: its judgment holds for its own
  /// proposition only and is never a semantic proof.
  Structural
  /// A Boolean semantic record whose judgment is `unknown`.
  Undecided
  /// A Boolean semantic record that cannot be admitted: no subject, no model,
  /// an abstract model, another model kind, a site the model does not own.
  Rejected
}

///|
pub fn EvidenceAdmission::text(self : EvidenceAdmission) -> String {
  match self {
    CurrentSemantic => "current_semantic_evidence"
    Historical => "historical_observation"
    Structural => "structural_observation"
    Undecided => "undecided_evidence"
    Rejected => "rejected_semantic_evidence"
  }
}

///|
/// One record, interpreted.
#derive(Eq, Debug)
pub struct EvidenceInterpretation {
  /// `proven`, `refuted` or `unknown`, as stored.
  raw_judgment : String
  /// The judgment a consumer may act on: the raw one for current semantic
  /// evidence and structural observations, `unknown` otherwise.
  effective_judgment : String
  admission : EvidenceAdmission
  /// A stable reason code.
  reason : String
  /// What the code means for this record.
  detail : String
}

///|
pub fn EvidenceInterpretation::raw_judgment(
  self : EvidenceInterpretation,
) -> String {
  self.raw_judgment
}

///|
pub fn EvidenceInterpretation::effective_judgment(
  self : EvidenceInterpretation,
) -> String {
  self.effective_judgment
}

///|
pub fn EvidenceInterpretation::admission(
  self : EvidenceInterpretation,
) -> EvidenceAdmission {
  self.admission
}

///|
pub fn EvidenceInterpretation::reason(self : EvidenceInterpretation) -> String {
  self.reason
}

///|
pub fn EvidenceInterpretation::detail(self : EvidenceInterpretation) -> String {
  self.detail
}

///|
/// Whether the effective judgment may be relied on as it stands: current
/// semantic evidence, or a structural observation about its own proposition.
pub fn EvidenceInterpretation::admissible(
  self : EvidenceInterpretation,
) -> Bool {
  self.admission is (CurrentSemantic | Structural)
}

///|
fn not_decisive(
  record : CandidateEvidence,
  admission : EvidenceAdmission,
  reason : String,
  detail : String,
) -> EvidenceInterpretation {
  {
    raw_judgment: record.judgment,
    effective_judgment: "unknown",
    admission,
    reason,
    detail,
  }
}

///|
fn withdrawn_detail(version : String) -> (String, String) {
  if version == "semantic-local/2" {
    (
      "withdrawn_semantic_model", "legacy_path_qualified_semantics: semantic-local/2 decided predicate equivalence on the sites' paths, so its record is not a global equivalence proof",
    )
  } else if version == "semantic-local/3" {
    (
      "withdrawn_semantic_model", "legacy_incomplete_site_quantification: semantic-local/3 could omit unsupported sites from the universal; rescan with semantic-local/4",
    )
  } else {
    (
      "unrecognized_semantic_model",
      "\{version} is not a current semantic model; rescan with semantic-local/4",
    )
  }
}

///|
/// Interprets one validated record of a dataset analysed with
/// `semantic_version`.
///
/// A Boolean semantic record is current only when its dataset and its model
/// are of a current version, it has a typed subject, it names a program model
/// of the finite Boolean kind whose declaration owns every site of that
/// subject, and it states exactly the model's assumptions. Which subject a
/// consumer needs (all sites, a pair, one exact site) is the consumer's
/// question; the witness of a refutation is checked by `valid_witness`.
pub fn interpret_evidence(
  record : CandidateEvidence,
  semantic_version~ : String,
) -> EvidenceInterpretation {
  if !boolean_semantic_propositions.contains(record.proposition) {
    return {
      raw_judgment: record.judgment,
      effective_judgment: record.judgment,
      admission: Structural,
      reason: "structural_observation",
      detail: "a structural or data-flow observation about \{record.proposition}, never a semantic proof",
    }
  }
  if !current_semantic_versions.contains(semantic_version) {
    let (reason, detail) = withdrawn_detail(semantic_version)
    return not_decisive(record, Historical, reason, detail)
  }
  let identity = match (record.model_id, record.model_identity) {
    (None, _) =>
      return not_decisive(
        record,
        Rejected,
        "no_model",
        "the record states no model, so it is not a semantic judgment",
      )
    (Some(_), None) =>
      return not_decisive(
        record,
        Rejected,
        "undecoded_model",
        "the record's model identity was not decoded",
      )
    (Some(_), Some(identity)) => identity
  }
  let (kind, version, declaration) = match identity {
    Program(kind~, semantic_version~, declaration~, ..) =>
      (kind, semantic_version, declaration)
    Abstract(_) =>
      return not_decisive(
        record,
        Rejected,
        "abstract_model",
        "an abstract model is not a model of this program",
      )
  }
  if !current_semantic_versions.contains(version) {
    let (reason, detail) = withdrawn_detail(version)
    return not_decisive(record, Historical, reason, detail)
  }
  if record.judgment == "unknown" {
    return not_decisive(record, Undecided, "undecided", record.detail)
  }
  if kind != boolean_program_model_kind || record.model_kind != Some(kind) {
    return not_decisive(
      record,
      Rejected,
      "unsupported_model_kind",
      "the record's model is not the finite Boolean program model",
    )
  }
  if record.assumptions != identity.assumptions() ||
    record.model_assumptions != identity.assumptions() {
    return not_decisive(
      record,
      Rejected,
      "incompatible_assumptions",
      "the record's assumptions are not exactly its model's",
    )
  }
  let subject = match record.subject {
    Some(subject) => subject
    None =>
      return not_decisive(
        record,
        Rejected,
        "no_typed_subject",
        "the record has no typed subject, so it is an observation, not a scoped judgment",
      )
  }
  // Each judgment is stated over one kind of subject: an equivalence proof
  // over every site, its refutation over the pair that differs, a path fact
  // over one exact site whose premise is available.
  let valid_scope = match (record.proposition, record.judgment) {
    ("predicate_equivalence", "proven") =>
      subject.scope() == AllSites && subject.sites().length() >= 2
    ("predicate_equivalence", "refuted") =>
      subject.scope() == SitePair && subject.sites().length() == 2
    (
      "path_unsatisfiable"
      | "path_implies_condition"
      | "path_implies_negation",
      "proven"
      | "refuted",
    ) =>
      subject.scope() == ExactSite &&
      subject.sites().length() == 1 &&
      (match subject.path() {
        Some(path) => path.formula() is Some(_)
        None => false
      })
    _ => false
  }
  if !valid_scope {
    return not_decisive(
      record,
      Rejected,
      "incompatible_proposition_subject",
      "the evidence proposition and judgment require a different subject scope",
    )
  }
  for site in subject.sites() {
    match site.declaration() {
      Some(owner) if owner.model_declaration() == declaration => ()
      Some(_) =>
        return not_decisive(
          record,
          Rejected,
          "foreign_declaration",
          "the record's model belongs to another declaration than one of its sites",
        )
      None =>
        return not_decisive(
          record,
          Rejected,
          "unresolved_declaration",
          "a site of the record has no resolved declaration, so no model owns it",
        )
    }
  }
  if record.judgment == "refuted" {
    match valid_witness(identity, record.counterexample) {
      Ok(_) => ()
      Err(message) =>
        return not_decisive(record, Rejected, "invalid_witness", message)
    }
  }
  {
    raw_judgment: record.judgment,
    effective_judgment: record.judgment,
    admission: CurrentSemantic,
    reason: "current_semantic_evidence",
    detail: "decided in a current finite Boolean program model owned by every site of the subject",
  }
}

///|
/// The interpretation of one record of this set.
pub fn EvidenceSet::interpret(
  self : EvidenceSet,
  record : CandidateEvidence,
) -> EvidenceInterpretation {
  interpret_evidence(record, semantic_version=self.semantic_version)
}

///|
/// Whether `witness` is a complete valuation of the model's finite domain: it
/// exists, names every variable of the domain exactly once and nothing else,
/// with a Boolean value each (the type guarantees the last). A model with no
/// variables has exactly one valuation, so its witness is the empty one.
///
/// This checks the witness's shape and that it belongs to this model. It does
/// not evaluate the conditions, so it does not by itself show the valuation
/// refutes anything.
pub fn valid_witness(
  identity : @reason.ModelIdentity,
  witness : Array[(String, Bool)]?,
) -> Result[Unit, String] {
  let items = match witness {
    Some(items) => items
    None => return Err("the refutation carries no witness")
  }
  let domain = identity.binding_names()
  let seen : Array[String] = []
  for item in items {
    let (name, _) = item
    if seen.contains(name) {
      return Err("the witness assigns \{name} twice")
    }
    if !domain.contains(name) {
      return Err(
        "the witness assigns \{name}, which is not in the model's domain",
      )
    }
    seen.push(name)
  }
  for name in domain {
    if !seen.contains(name) {
      return Err("the witness does not assign the model's variable \{name}")
    }
  }
  Ok(())
}
