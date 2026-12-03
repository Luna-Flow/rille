// The on-disk encoding of a ledger: `ledger.json`, one JSON file per event,
// and canonical bytes for event identity. Nothing here touches the filesystem.

///|
/// The schema of `ledger.json` and of every event file.
pub let ledger_schema : String = "rille.ledger/1"

///|
pub let event_schema : String = "rille.ledger-event/1"

///|
/// A canonical JSON text: object keys sorted, arrays kept in order, no
/// insignificant whitespace. Identity is computed over these bytes, never over
/// a pretty-printed form.
pub fn canonical_json(json : Json) -> String {
  match json {
    Json::Null => "null"
    Json::True => "true"
    Json::False => "false"
    Json::Number(value, ..) => Json::number(value).stringify()
    Json::String(text) => Json::string(text).stringify()
    Json::Array(items) => {
      let parts : Array[String] = []
      for item in items {
        parts.push(canonical_json(item))
      }
      "[" + parts.join(",") + "]"
    }
    Json::Object(map) => {
      let keys : Array[String] = map.keys().collect()
      keys.sort()
      let parts : Array[String] = []
      for key in keys {
        let value = map.get(key).unwrap_or(Json::null())
        parts.push(Json::string(key).stringify() + ":" + canonical_json(value))
      }
      "{" + parts.join(",") + "}"
    }
  }
}

///|
/// The digest of canonical or arbitrary text.
pub fn digest(text : String) -> String {
  @inventory.digest_text(text)
}

///|
fn field_of(json : Json, key : String) -> Json? {
  match json {
    Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn require_string(json : Json, key : String) -> String raise LedgerError {
  match field_of(json, key) {
    Some(Json::String(text)) => text
    Some(_) => raise InvalidLedger(message="\{key} is not a string")
    None => raise InvalidLedger(message="\{key} is missing")
  }
}

///|
fn optional_string(json : Json, key : String) -> String? raise LedgerError {
  match field_of(json, key) {
    Some(Json::String(text)) => Some(text)
    Some(Json::Null) => None
    Some(_) => raise InvalidLedger(message="\{key} is not a string or null")
    None => None
  }
}

///|
fn require_int(json : Json, key : String) -> Int32 raise LedgerError {
  match field_of(json, key) {
    Some(Json::Number(value, ..)) => {
      let rounded = value.to_int()
      if rounded.to_double() != value || rounded < 0 {
        raise InvalidLedger(message="\{key} is not a non-negative integer")
      }
      rounded
    }
    _ => raise InvalidLedger(message="\{key} is missing or not a number")
  }
}

///|
fn string_array(json : Json, key : String) -> Array[String] raise LedgerError {
  match field_of(json, key) {
    Some(Json::Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          Json::String(text) => out.push(text)
          _ => raise InvalidLedger(message="\{key} holds a non-string")
        }
      }
      out
    }
    Some(Json::Null) => []
    Some(_) => raise InvalidLedger(message="\{key} is not an array")
    None => []
  }
}

///|
/// A required array: a missing key or `null` is refused, never read as empty.
/// Every array of a claim, evidence, decision or witness is required; the
/// ledger has no optional arrays.
fn required_string_array(
  json : Json,
  key : String,
) -> Array[String] raise LedgerError {
  match field_of(json, key) {
    Some(Json::Array(_)) => string_array(json, key)
    Some(Json::Null) =>
      raise InvalidLedger(message="\{key} is null, not an array")
    Some(_) => raise InvalidLedger(message="\{key} is not an array")
    None => raise InvalidLedger(message="\{key} is missing")
  }
}

///|
fn required_json_array(
  json : Json,
  key : String,
) -> Array[Json] raise LedgerError {
  match field_of(json, key) {
    Some(Json::Array(items)) => items
    Some(Json::Null) =>
      raise InvalidLedger(message="\{key} is null, not an array")
    Some(_) => raise InvalidLedger(message="\{key} is not an array")
    None => raise InvalidLedger(message="\{key} is missing")
  }
}

///|
pub fn ledger_meta_json(meta : LedgerMeta) -> Json {
  {
    "schema": meta.schema,
    "dataset_id": meta.dataset_id,
    "source_snapshot_id": meta.source_snapshot_id,
    "analysis_key": meta.analysis_key,
  }
}

///|
/// Reads `ledger.json`, checking its schema.
pub fn ledger_meta_of_json(json : Json) -> LedgerMeta raise LedgerError {
  let schema = require_string(json, "schema")
  if schema != ledger_schema {
    raise SchemaMismatch(message="the ledger schema is \{schema}")
  }
  {
    schema,
    dataset_id: require_string(json, "dataset_id"),
    source_snapshot_id: require_string(json, "source_snapshot_id"),
    analysis_key: require_string(json, "analysis_key"),
  }
}

///|
pub fn location_json(location : LedgerLocation) -> Json {
  {
    "file": location.file,
    "start": [location.start_line, location.start_col],
    "end": [location.end_line, location.end_col],
  }
}

///|
pub fn location_of_json(json : Json) -> LedgerLocation raise LedgerError {
  let (start_line, start_col) = pair_of(json, "start")
  let (end_line, end_col) = pair_of(json, "end")
  {
    file: require_string(json, "file"),
    start_line,
    start_col,
    end_line,
    end_col,
  }
}

///|
fn pair_of(json : Json, key : String) -> (Int32, Int32) raise LedgerError {
  match field_of(json, key) {
    Some(Json::Array(items)) =>
      if items.length() != 2 {
        raise InvalidLedger(message="\{key} is not a [line, column] pair")
      } else {
        (number_of(items[0], key), number_of(items[1], key))
      }
    _ => raise InvalidLedger(message="\{key} is not a [line, column] pair")
  }
}

///|
fn number_of(json : Json, key : String) -> Int32 raise LedgerError {
  match json {
    Json::Number(value, ..) => {
      let rounded = value.to_int()
      if rounded.to_double() != value || rounded < 0 {
        raise InvalidLedger(message="\{key} is not a non-negative integer")
      }
      rounded
    }
    _ => raise InvalidLedger(message="\{key} is not a number")
  }
}

///|
pub fn contract_ref_json(reference : ContractRef) -> Json {
  {
    "file": reference.file,
    "line": reference.line,
    "description": reference.description,
  }
}

///|
pub fn contract_ref_of_json(json : Json) -> ContractRef raise LedgerError {
  {
    file: require_string(json, "file"),
    line: require_int(json, "line"),
    description: require_string(json, "description"),
  }
}

///|
pub fn claim_json(claim : Claim) -> Json {
  {
    "claim_id": claim.claim_id,
    "candidate_ids": claim.candidate_ids.map(Json::string),
    "root_cause_key": claim.root_cause_key,
    "kind": claim.kind.text(),
    "proposition": claim.proposition,
    "locations": claim.locations.map(location_json),
    "assumptions": claim.assumptions.map(Json::string),
    "target_restrictions": claim.target_restrictions.map(Json::string),
    "contract_refs": claim.contract_refs.map(contract_ref_json),
    "would_change_my_mind": claim.would_change_my_mind,
    "proposed_remedy": match claim.proposed_remedy {
      Some(text) => Json::string(text)
      None => Json::null()
    },
  }
}

///|
pub fn claim_of_json(json : Json) -> Claim raise LedgerError {
  let kind_text = require_string(json, "kind")
  let kind = match ClaimKind::parse(kind_text) {
    Some(kind) => kind
    None => raise InvalidLedger(message="unknown claim kind \{kind_text}")
  }
  let locations : Array[LedgerLocation] = []
  for item in required_json_array(json, "locations") {
    locations.push(location_of_json(item))
  }
  let contract_refs : Array[ContractRef] = []
  for item in required_json_array(json, "contract_refs") {
    contract_refs.push(contract_ref_of_json(item))
  }
  {
    claim_id: require_string(json, "claim_id"),
    candidate_ids: required_string_array(json, "candidate_ids"),
    root_cause_key: require_string(json, "root_cause_key"),
    kind,
    proposition: require_string(json, "proposition"),
    locations,
    assumptions: required_string_array(json, "assumptions"),
    target_restrictions: required_string_array(json, "target_restrictions"),
    contract_refs,
    would_change_my_mind: require_string(json, "would_change_my_mind"),
    proposed_remedy: optional_string(json, "proposed_remedy"),
  }
}

///|
pub fn artifact_json(artifact : SubmittedArtifact) -> Json {
  { "path": artifact.path, "sha256": artifact.sha256 }
}

///|
pub fn artifact_of_json(json : Json) -> SubmittedArtifact raise LedgerError {
  {
    path: require_string(json, "path"),
    sha256: require_string(json, "sha256"),
  }
}

///|
/// Whether a JSON value contains a non-finite number. Such a value cannot be
/// canonicalized deterministically and is refused.
fn check_finite(json : Json) -> Unit raise LedgerError {
  match json {
    Json::Number(value, ..) =>
      if !value.is_finite() {
        raise InvalidLedger(message="a non-finite number is not allowed")
      }
    Json::Array(items) =>
      for item in items {
        check_finite(item)
      }
    Json::Object(map) =>
      for pair in map {
        check_finite(pair.1)
      }
    _ => ()
  }
}

///|
pub fn counterexample_json(witness : Counterexample) -> Json {
  {
    "input": witness.input,
    "expected": witness.expected,
    "observed": witness.observed,
    "target": witness.target,
    "assumptions": witness.assumptions.map(Json::string),
  }
}

///|
/// A counterexample must be a structured object with all five fields; a null,
/// empty or malformed object is refused, and so is a witness whose expected and
/// observed values are identical (that is not a mismatch).
pub fn counterexample_of_json(json : Json) -> Counterexample raise LedgerError {
  let map = match json {
    Json::Object(map) => map
    _ => raise InvalidLedger(message="a counterexample must be an object")
  }
  for key in ["input", "expected", "observed", "target", "assumptions"] {
    if !map.contains(key) {
      raise InvalidLedger(message="a counterexample has no \{key} field")
    }
  }
  let input = map.get("input").unwrap_or(Json::null())
  let expected = map.get("expected").unwrap_or(Json::null())
  let observed = map.get("observed").unwrap_or(Json::null())
  check_finite(input)
  check_finite(expected)
  check_finite(observed)
  if canonical_json(expected) == canonical_json(observed) {
    raise InvalidLedger(
      message="a counterexample needs expected and observed values that differ",
    )
  }
  let target = require_string(json, "target")
  if target.trim().is_empty() {
    raise InvalidLedger(message="a counterexample names no target")
  }
  {
    input,
    expected,
    observed,
    target,
    assumptions: required_string_array(json, "assumptions"),
  }
}

///|
pub fn evidence_json(evidence : LedgerEvidence) -> Json {
  {
    "claim_id": evidence.claim_id,
    "evidence_id": evidence.evidence_id,
    "method": evidence.evidence_method.text(),
    "relation": evidence.relation.text(),
    "statement": evidence.statement,
    "artifact_refs": evidence.artifacts.map(artifact_json),
    "analyzer_evidence_ids": evidence.analyzer_evidence_ids.map(Json::string),
    "source_refs": evidence.source_refs.map(location_json),
    "limitations": evidence.limitations.map(Json::string),
    "counterexample": match evidence.counterexample {
      Some(witness) => counterexample_json(witness)
      None => Json::null()
    },
  }
}

///|
pub fn evidence_of_json(json : Json) -> LedgerEvidence raise LedgerError {
  let method_text = require_string(json, "method")
  let evidence_method = match EvidenceMethod::parse(method_text) {
    Some(value) => value
    None =>
      raise InvalidLedger(message="unknown evidence method \{method_text}")
  }
  let relation_text = require_string(json, "relation")
  let relation = match EvidenceRelation::parse(relation_text) {
    Some(value) => value
    None =>
      raise InvalidLedger(message="unknown evidence relation \{relation_text}")
  }
  let artifacts : Array[SubmittedArtifact] = []
  for item in required_json_array(json, "artifact_refs") {
    artifacts.push(artifact_of_json(item))
  }
  let source_refs : Array[LedgerLocation] = []
  for item in required_json_array(json, "source_refs") {
    source_refs.push(location_of_json(item))
  }
  let counterexample = match field_of(json, "counterexample") {
    Some(Json::Null) => None
    Some(value) => Some(counterexample_of_json(value))
    None =>
      raise InvalidLedger(
        message="the evidence record has no counterexample key",
      )
  }
  {
    claim_id: require_string(json, "claim_id"),
    evidence_id: require_string(json, "evidence_id"),
    evidence_method,
    relation,
    statement: require_string(json, "statement"),
    artifacts,
    analyzer_evidence_ids: required_string_array(json, "analyzer_evidence_ids"),
    source_refs,
    limitations: required_string_array(json, "limitations"),
    counterexample,
  }
}

///|
pub fn decision_json(decision : LedgerDecision) -> Json {
  {
    "claim_id": decision.claim_id,
    "judgment": decision.judgment.text(),
    "disposition": decision.disposition.text(),
    "evidence_ids": decision.evidence_ids.map(Json::string),
    "reason": decision.reason,
    "reviewer": decision.reviewer,
  }
}

///|
pub fn decision_of_json(json : Json) -> LedgerDecision raise LedgerError {
  let judgment_text = require_string(json, "judgment")
  let judgment = match ClaimJudgment::parse(judgment_text) {
    Some(judgment) => judgment
    None => raise InvalidLedger(message="unknown judgment \{judgment_text}")
  }
  let disposition_text = require_string(json, "disposition")
  let disposition = match Disposition::parse(disposition_text) {
    Some(disposition) => disposition
    None =>
      raise InvalidLedger(message="unknown disposition \{disposition_text}")
  }
  {
    claim_id: require_string(json, "claim_id"),
    judgment,
    disposition,
    evidence_ids: required_string_array(json, "evidence_ids"),
    reason: require_string(json, "reason"),
    reviewer: require_string(json, "reviewer"),
  }
}

///|
pub fn annotation_json(annotation : Annotation) -> Json {
  {
    "candidate_id": annotation.candidate,
    "state": annotation.state.text(),
    "note": annotation.note,
  }
}

///|
pub fn annotation_of_json(json : Json) -> Annotation raise LedgerError {
  let state_text = require_string(json, "state")
  let state = match InvestigationState::parse(state_text) {
    Some(state) => state
    None =>
      raise InvalidLedger(message="unknown investigation state \{state_text}")
  }
  {
    candidate: require_string(json, "candidate_id"),
    state,
    note: require_string(json, "note"),
  }
}

///|
/// The identity of an event: SHA-256 over the canonical form of its framed
/// fields, sequence and previous event included.
pub fn event_id_of(
  seq : Int32,
  prev : String?,
  dataset_id : String,
  kind : String,
  payload : Json,
) -> String {
  let framed : Json = {
    "schema": event_schema,
    "seq": seq,
    "prev": match prev {
      Some(text) => Json::string(text)
      None => Json::null()
    },
    "dataset_id": dataset_id,
    "type": kind,
    "payload": payload,
  }
  digest(canonical_json(framed))
}

///|
pub fn event_json(event : LedgerEvent) -> Json {
  {
    "schema": event.schema,
    "seq": event.seq,
    "prev": match event.prev {
      Some(text) => Json::string(text)
      None => Json::null()
    },
    "event_id": event.event_id,
    "dataset_id": event.dataset_id,
    "type": event.kind,
    "payload": event.payload,
  }
}

///|
/// Reads one event file. The schema, the sequence and the event id are
/// checked; `dataset_id` is checked by the replay against the ledger meta.
pub fn event_of_json(json : Json) -> LedgerEvent raise LedgerError {
  let schema = require_string(json, "schema")
  if schema != event_schema {
    raise SchemaMismatch(message="the event schema is \{schema}")
  }
  let seq = require_int(json, "seq")
  let prev = optional_string(json, "prev")
  let dataset_id = require_string(json, "dataset_id")
  let kind = require_string(json, "type")
  let payload = field_of(json, "payload").unwrap_or(Json::null())
  let event_id = require_string(json, "event_id")
  let expected = event_id_of(seq, prev, dataset_id, kind, payload)
  if expected != event_id {
    raise InvalidLedger(
      message="the event id of sequence \{seq} does not match its content",
    )
  }
  { schema, seq, prev, event_id, dataset_id, kind, payload, }
}

///|
/// The relative path of an event, zero-padded so a directory listing sorts.
pub fn event_path(seq : Int32) -> String {
  "events/" + pad(seq.to_string(), 12) + ".json"
}

///|
/// `String::repeat` for a count that is never negative.
fn pad(text : String, width : Int32) -> String {
  let mut out = text
  while out.length() < width {
    out = "0" + out
  }
  out
}

///|
/// The normalized text length of a JSON document, for the byte budget.
pub fn document_bytes(json : Json) -> Int32 {
  @utf8.encode(json.stringify()).length() + 1
}
