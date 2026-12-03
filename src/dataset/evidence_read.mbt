// One candidate's evidence records, read back from a stored dataset. The
// dataset layer owns the artifact format, so it is the only place that turns a
// reference into records: a reader outside this package never decides which
// file holds a candidate's records, and never sees a record that belongs to
// another candidate or another dataset.

///|
/// One evidence record of one candidate, reduced to what a consumer may rely
/// on: the identity of the record, the proposition it states, its judgment and
/// how that judgment was obtained. `detail` is the verification of a proof, or
/// the reason a refutation or an unknown gives.
pub struct CandidateEvidence {
  id : String
  proposition : String
  judgment : String
  necessary : Bool
  verification_method : String
  detail : String
  model_id : String?
  /// The exact typed subject, decoded and checked against the candidate; `None`
  /// for a record that has none (an older dataset).
  subject : EvidenceSubject?
  /// The model's kind and assumptions as the record stores them, `None` when
  /// the record names no model.
  model_kind : String?
  model_assumptions : Array[String]
  /// The assumptions the record itself states.
  assumptions : Array[String]
  /// The witness of a refutation, empty otherwise.
  counterexample : Array[(String, Bool)]
}

///|
/// Build one record by hand. The reader is what validates a stored record; this
/// constructor exists so a consumer — and a test — can state a record without
/// writing a dataset first.
pub fn CandidateEvidence::new(
  id~ : String,
  proposition~ : String,
  judgment~ : String,
  necessary~ : Bool,
  verification_method~ : String,
  detail~ : String,
  model_id~ : String?,
  subject~ : EvidenceSubject? = None,
  model_kind~ : String? = None,
  model_assumptions~ : Array[String] = [],
  assumptions~ : Array[String] = [],
  counterexample~ : Array[(String, Bool)] = [],
) -> CandidateEvidence {
  {
    id,
    proposition,
    judgment,
    necessary,
    verification_method,
    detail,
    model_id,
    subject,
    model_kind,
    model_assumptions: model_assumptions.copy(),
    assumptions: assumptions.copy(),
    counterexample: counterexample.copy(),
  }
}

///|
pub fn CandidateEvidence::model_kind(self : CandidateEvidence) -> String? {
  self.model_kind
}

///|
pub fn CandidateEvidence::model_assumptions(
  self : CandidateEvidence,
) -> Array[String] {
  self.model_assumptions.copy()
}

///|
pub fn CandidateEvidence::assumptions(
  self : CandidateEvidence,
) -> Array[String] {
  self.assumptions.copy()
}

///|
pub fn CandidateEvidence::counterexample(
  self : CandidateEvidence,
) -> Array[(String, Bool)] {
  self.counterexample.copy()
}

///|
/// A required array of strings, typed; a missing or mistyped one is an error.
fn record_strings(
  json : Json,
  key : String,
  what : String,
) -> Array[String] raise DatasetError {
  let out : Array[String] = []
  for item in require_array(json, key, what) {
    match item {
      Json::String(text) => out.push(text)
      _ => raise InvalidJson(message="\{what}: \{key} holds a non-string")
    }
  }
  out
}

///|
/// The stored model of a record: `None` for an explicit null, otherwise every
/// field present and typed.
fn record_model(
  record : Json,
  what : String,
) -> (String, String, Array[String])? raise DatasetError {
  match json_field(record, "model") {
    None | Some(Json::Null) => None
    Some(Json::Object(_) as model) => {
      let id = require_string(model, "id", what + ": model")
      if id == "" {
        raise InvalidJson(message="\{what}: the model id is empty")
      }
      let kind = require_string(model, "kind", what + ": model")
      let assumptions = record_strings(model, "assumptions", what + ": model")
      ignore(record_strings(model, "domain", what + ": model"))
      Some((id, kind, assumptions))
    }
    Some(_) => raise InvalidJson(message="\{what}: the model is malformed")
  }
}

///|
/// The counterexample of a refuted record, strictly typed.
fn record_counterexample(
  record : Json,
  what : String,
) -> Array[(String, Bool)] raise DatasetError {
  let judgment = at(record, "judgment")
  if evidence_judgment(record) != "refuted" {
    return []
  }
  let out : Array[(String, Bool)] = []
  for item in require_array(judgment, "counterexample", what) {
    let variable = require_string(item, "variable", what + ": counterexample")
    match json_field(item, "value") {
      Some(Json::True) => out.push((variable, true))
      Some(Json::False) => out.push((variable, false))
      _ =>
        raise InvalidJson(
          message="\{what}: a counterexample value is not a boolean",
        )
    }
  }
  out
}

///|
pub fn CandidateEvidence::subject(self : CandidateEvidence) -> EvidenceSubject? {
  self.subject
}

///|
pub fn CandidateEvidence::id(self : CandidateEvidence) -> String {
  self.id
}

///|
pub fn CandidateEvidence::proposition(self : CandidateEvidence) -> String {
  self.proposition
}

///|
/// `proven`, `refuted` or `unknown`; the string the stored record carries.
pub fn CandidateEvidence::judgment(self : CandidateEvidence) -> String {
  self.judgment
}

///|
/// Whether the producer marked this record as a necessary obligation of a
/// rewrite, rather than an observation.
pub fn CandidateEvidence::necessary(self : CandidateEvidence) -> Bool {
  self.necessary
}

///|
pub fn CandidateEvidence::verification_method(
  self : CandidateEvidence,
) -> String {
  self.verification_method
}

///|
pub fn CandidateEvidence::detail(self : CandidateEvidence) -> String {
  self.detail
}

///|
pub fn CandidateEvidence::model_id(self : CandidateEvidence) -> String? {
  self.model_id
}

///|
/// The model id of a record as a string, or none when it has no model.
fn model_id_of(record : Json) -> String? {
  match evidence_model_id(record) {
    Json::String(text) => if text == "" { None } else { Some(text) }
    _ => None
  }
}

///|
/// The judgment of one record, with the text that belongs to it: a proof
/// states how it was verified, a refutation or an unknown states its reason.
/// A judgment with the wrong shape is an error, never an empty reason.
fn judgment_detail(record : Json, what : String) -> String raise DatasetError {
  let judgment = at(record, "judgment")
  match evidence_judgment(record) {
    "proven" => require_string(judgment, "verification", what)
    "refuted" => require_string(judgment, "reason", what)
    "unknown" => require_string(judgment, "reason", what)
    _ =>
      raise InvalidJson(message="\{what}: the judgment is missing or malformed")
  }
}

///|
/// The candidate record itself, by exact identity. A candidate id is never
/// matched by prefix or by summary: an unknown id is `NotFound`.
pub fn DatasetView::candidate(
  self : DatasetView,
  id~ : String,
) -> Json raise DatasetError {
  match find_candidate(self.candidates, id) {
    Some(candidate) => candidate
    None => raise NotFound(id~)
  }
}

///|
/// Every evidence record this dataset stores for one candidate, in file order,
/// read only by the artifact reference the candidate declares.
///
/// A candidate that declares no evidence has none — a `--profile structural`
/// dataset declares none for any candidate. A declared id with no stored
/// record, a record that names another candidate or another dataset, a
/// duplicate id, an empty proposition and a malformed judgment are all errors,
/// so a count is never silently short.
pub fn DatasetView::candidate_evidence(
  self : DatasetView,
  id~ : String,
  io~ : QueryIo,
) -> Array[CandidateEvidence] raise DatasetError {
  let candidate = self.candidate(id~)
  let context = "evidence of \{id}"
  let declared : Array[String] = []
  for item in require_array(candidate, "evidence_ids", context) {
    let text = require_string_of(item, "\{context}: an evidence id")
    if declared.contains(text) {
      raise InvalidJson(
        message="\{context}: the candidate declares \{text} twice",
      )
    }
    declared.push(text)
  }
  if declared.length() == 0 {
    return []
  }
  let path = "evidence/" +
    strip_candidate_prefix(candidate_id(candidate)) +
    ".jsonl"
  let records = parse_jsonl(io.read(path))
  let expected_dataset = expected_evidence_dataset(self, id)
  let owner_id = candidate_id(candidate)
  let out : Array[CandidateEvidence] = []
  let stored : Map[String, Unit] = Map([])
  for record in records {
    let record_id = require_string(record, "id", context)
    if stored.contains(record_id) {
      raise InvalidJson(
        message="\{context}: duplicate evidence id \{record_id}",
      )
    }
    stored[record_id] = ()
    let owner = require_string(record, "candidate", context)
    if owner != owner_id {
      raise InvalidJson(
        message="\{context}: a record belongs to candidate \{owner}",
      )
    }
    let dataset = require_string(record, "dataset", context)
    if dataset != expected_dataset {
      raise InvalidJson(
        message="\{context}: a record belongs to dataset \{dataset}, the dataset is \{expected_dataset}",
      )
    }
    let proposition = require_string(record, "proposition", context)
    if proposition == "" {
      raise InvalidJson(
        message="\{context}: record \{record_id} states no proposition",
      )
    }
    let what = "\{context}: record \{record_id}"
    let subject = match
      decode_evidence_subject(
        record,
        candidate,
        source_snapshot=self.snapshot_id(),
        target=manifest_target(self.manifest()),
        what~,
      ) {
      Ok(subject) => subject
      Err(message) => raise InvalidJson(message~)
    }
    let model = record_model(record, what)
    // A program model is bound to one snapshot and target: a record whose
    // framed model id names another one, or whose stated kind differs from the
    // id's, does not belong to this analysis.
    match model {
      Some((model_id, kind, _)) =>
        match model_program_inputs(model_id) {
          Some((snapshot, target, id_kind, _)) =>
            if snapshot != self.snapshot_id() ||
              target != manifest_target(self.manifest()) ||
              id_kind != kind {
              raise InvalidJson(
                message="\{what}: the model belongs to another snapshot, target or model kind",
              )
            }
          None => ()
        }
      None => ()
    }
    out.push({
      id: record_id,
      proposition,
      judgment: evidence_judgment(record),
      necessary: require_bool(record, "necessary", context),
      verification_method: require_string(
        record, "verification_method", context,
      ),
      detail: judgment_detail(record, what),
      model_id: model_id_of(record),
      subject,
      model_kind: model.map(m => m.1),
      model_assumptions: match model {
        Some(m) => m.2
        None => []
      },
      assumptions: record_strings(record, "assumptions", what),
      counterexample: record_counterexample(record, what),
    })
  }
  for declared_id in declared {
    if !stored.contains(declared_id) {
      raise InvalidJson(
        message="\{context}: declared \{declared_id} has no record",
      )
    }
  }
  if stored.length() != declared.length() {
    raise InvalidJson(
      message="\{context}: \{stored.length()} records for \{declared.length()} declared ids",
    )
  }
  out
}

///|
/// One candidate's evidence as the reader validated it. Only
/// `DatasetView::evidence_set` makes one, so a consumer that takes an
/// `EvidenceSet` — the rewrite plan — never sees a hand-built record as machine
/// evidence. The set is bound to its candidate, dataset, analysis snapshot,
/// target and semantic model version.
pub struct EvidenceSet {
  priv candidate : String
  priv dataset : String
  priv source_snapshot : String
  priv target : String
  priv semantic_version : String
  priv sites : Array[String]
  priv records : Array[CandidateEvidence]
}

///|
pub fn EvidenceSet::candidate(self : EvidenceSet) -> String {
  self.candidate
}

///|
pub fn EvidenceSet::dataset(self : EvidenceSet) -> String {
  self.dataset
}

///|
pub fn EvidenceSet::source_snapshot(self : EvidenceSet) -> String {
  self.source_snapshot
}

///|
pub fn EvidenceSet::target(self : EvidenceSet) -> String {
  self.target
}

///|
pub fn EvidenceSet::semantic_version(self : EvidenceSet) -> String {
  self.semantic_version
}

///|
/// The candidate's site texts, in the candidate's order, possibly repeated
/// when two exact sites share a display text.
pub fn EvidenceSet::sites(self : EvidenceSet) -> Array[String] {
  self.sites.copy()
}

///|
pub fn EvidenceSet::records(self : EvidenceSet) -> Array[CandidateEvidence] {
  self.records.copy()
}

///|
/// The validated evidence set of one candidate: every record read and checked
/// as `candidate_evidence` does, bound to the dataset's identity.
pub fn DatasetView::evidence_set(
  self : DatasetView,
  id~ : String,
  io~ : QueryIo,
) -> EvidenceSet raise DatasetError {
  let candidate = self.candidate(id~)
  let records = self.candidate_evidence(id~, io~)
  let sites : Array[String] = []
  match json_field(candidate, "sites") {
    Some(Json::Array(items)) =>
      for item in items {
        match json_field(item, "site") {
          Some(Json::String(text)) => sites.push(text)
          _ => raise InvalidJson(message="candidate \{id}: a site has no text")
        }
      }
    _ => raise InvalidJson(message="candidate \{id}: no site array")
  }
  {
    candidate: candidate_id(candidate),
    dataset: self.dataset_id(),
    source_snapshot: self.snapshot_id(),
    target: manifest_target(self.manifest()),
    semantic_version: self.semantic_model_version(),
    sites,
    records,
  }
}

///|
/// The program inputs a model identity text names: source snapshot, target,
/// kind and semantic version. `None` for an abstract model or a text that is
/// not exactly the framed `model-identity/v1` encoding.
pub fn model_program_inputs(id : String) -> (String, String, String, String)? {
  let bytes = @utf8.encode(id)
  let mut pos = 0
  let atom = () => {
    let mut len = 0
    let mut digits = 0
    while pos < bytes.length() && bytes[pos] >= b'0' && bytes[pos] <= b'9' {
      if digits >= 9 {
        return None
      }
      len = len * 10 + (bytes[pos].to_int() - '0'.to_int())
      pos += 1
      digits += 1
    }
    if digits == 0 || pos >= bytes.length() || bytes[pos] != b':' {
      return None
    }
    pos += 1
    if pos + len > bytes.length() {
      return None
    }
    let text = @utf8.decode(bytes[pos:pos + len]) catch { _ => return None }
    pos += len
    Some(text)
  }
  match (atom(), atom(), atom()) {
    (Some("model-identity/v1"), Some(_), Some("program")) => ()
    _ => return None
  }
  match (atom(), atom(), atom(), atom(), atom()) {
    (Some(snapshot), Some(target), Some(_declaration), Some(kind), Some(version)
    ) => Some((snapshot, target, kind, version))
    _ => None
  }
}
