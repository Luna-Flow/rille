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
) -> CandidateEvidence {
  {
    id,
    proposition,
    judgment,
    necessary,
    verification_method,
    detail,
    model_id,
  }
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
