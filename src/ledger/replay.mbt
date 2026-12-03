// Replay: the ordered events become state. Nothing is inferred from a file
// name, an mtime or a display string; a ledger that breaks the chain is
// refused, never repaired.

///|

///|
fn require_unique(
  items : Array[String],
  what : String,
  owner : String,
) -> Unit raise LedgerError {
  let seen : Map[String, Unit] = Map([])
  for item in items {
    if seen.contains(item) {
      raise InvalidLedger(message="\{owner} names the \{what} \{item} twice")
    }
    seen[item] = ()
  }
}

///|
fn require_non_blank(text : String, what : String) -> Unit raise LedgerError {
  if text.trim().is_empty() {
    raise InvalidLedger(message="\{what} is blank")
  }
}

///|
/// Whether a text is a lowercase 64-digit SHA-256 digest.
fn is_lower_hex_sha256(text : String) -> Bool {
  text.length() == 64 &&
  text.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))
}

///|
/// Whether a submitted artifact path is a normalized relative path below
/// `artifacts/`, with no escape and no absolute form.
pub fn is_safe_artifact_path(path : String) -> Bool {
  if path == "" || path.has_prefix("/") || path.contains("\\") {
    return false
  }
  if !path.has_prefix("artifacts/") {
    return false
  }
  @dataset.is_normalized_path(path)
}

///|
fn check_annotation(
  state : LedgerState,
  annotation : Annotation,
) -> Unit raise LedgerError {
  ignore(state)
  if annotation.candidate == "" {
    raise InvalidLedger(message="an annotation names no candidate")
  }
  if annotation.state is Deferred && annotation.note.trim().is_empty() {
    raise InvalidLedger(
      message="deferring \{annotation.candidate} needs a note with its reason",
    )
  }
}

///|
fn append_annotation(
  state : LedgerState,
  payload : Json,
) -> Unit raise LedgerError {
  let annotation = annotation_of_json(payload)
  check_annotation(state, annotation)
  state.annotations[annotation.candidate] = annotation
  state.annotation_history.push(annotation)
}

///|
fn check_claim(state : LedgerState, claim : Claim) -> Unit raise LedgerError {
  require_non_blank(claim.claim_id, "the claim id")
  // The key groups claims an agent judged to share a root cause; it is kept
  // as written and never used for automatic semantic deduplication.
  require_non_blank(
    claim.root_cause_key,
    "the root_cause_key of \{claim.claim_id}",
  )
  require_unique(claim.candidate_ids, "candidate id", claim.claim_id)
  require_non_blank(claim.proposition, "the proposition of \{claim.claim_id}")
  require_non_blank(
    claim.would_change_my_mind,
    "would_change_my_mind of \{claim.claim_id}",
  )
  if claim.locations.length() == 0 {
    raise InvalidLedger(
      message="the claim \{claim.claim_id} has no source location",
    )
  }
  if state.claims.contains(claim.claim_id) {
    raise InvalidLedger(
      message="the claim \{claim.claim_id} already exists in this ledger",
    )
  }
}

///|
fn append_claim(state : LedgerState, payload : Json) -> Unit raise LedgerError {
  let claim = claim_of_json(payload)
  check_claim(state, claim)
  state.claims[claim.claim_id] = claim
  state.claim_order.push(claim.claim_id)
}

///|
fn check_evidence(
  state : LedgerState,
  evidence : LedgerEvidence,
) -> Unit raise LedgerError {
  require_non_blank(evidence.evidence_id, "the evidence id")
  require_non_blank(
    evidence.statement,
    "the statement of \{evidence.evidence_id}",
  )
  if !state.claims.contains(evidence.claim_id) {
    raise UnknownReference(
      message="the evidence \{evidence.evidence_id} names an unknown claim \{evidence.claim_id}",
    )
  }
  if state.evidence.contains(evidence.evidence_id) {
    raise InvalidLedger(
      message="the evidence \{evidence.evidence_id} already exists in this ledger",
    )
  }
  let artifact_paths : Map[String, Unit] = Map([])
  for artifact in evidence.artifacts {
    if !is_safe_artifact_path(artifact.path) {
      raise UnsafePath(
        message="the artifact path \{artifact.path} is not under artifacts/",
      )
    }
    if artifact_paths.contains(artifact.path) {
      raise InvalidLedger(
        message="the artifact \{artifact.path} is referenced twice",
      )
    }
    artifact_paths[artifact.path] = ()
    if !is_lower_hex_sha256(artifact.sha256) {
      raise InvalidLedger(
        message="the artifact \{artifact.path} has no lowercase 64-digit SHA-256 digest",
      )
    }
  }
  require_unique(
    evidence.analyzer_evidence_ids,
    "analyzer evidence id",
    evidence.evidence_id,
  )
  let analyzer_fact = evidence.evidence_method is AnalyzerFact
  if evidence.analyzer_evidence_ids.length() > 0 && !analyzer_fact {
    raise InvalidLedger(
      message="only analyzer_fact evidence may cite analyzer evidence ids",
    )
  }
  if analyzer_fact && evidence.analyzer_evidence_ids.length() == 0 {
    raise InvalidLedger(
      message="analyzer_fact evidence must cite the analyzer records it uses",
    )
  }
  // A method that reports a result must carry it: a file name alone is not a
  // compilation, a differential test or a measurement.
  match evidence.evidence_method {
    CompileCheck | DifferentialTest | Benchmark =>
      if evidence.artifacts.length() == 0 {
        raise InvalidLedger(
          message="\{evidence.evidence_method.text()} evidence needs an artifact with its result",
        )
      }
    _ => ()
  }
  // The relation must match the record's content before any reference rule: a
  // contradiction needs a witness or a source contradiction, and a support is
  // not a refutation.
  match evidence.relation {
    Supports =>
      if evidence.counterexample is Some(_) {
        raise InvalidLedger(
          message="supporting evidence cannot carry a counterexample",
        )
      }
    Contradicts =>
      match evidence.counterexample {
        Some(_) => ()
        None =>
          if evidence.source_refs.length() == 0 {
            raise InvalidLedger(
              message="contradicting evidence needs a structured counterexample or a source reference",
            )
          }
      }
    Inconclusive => ()
  }
  // Every record needs at least one real supporting reference: a source span, a
  // verified analyzer record, an artifact, or a structured witness. A method
  // label alone is not evidence.
  if evidence.artifacts.length() == 0 &&
    evidence.source_refs.length() == 0 &&
    evidence.analyzer_evidence_ids.length() == 0 &&
    evidence.counterexample is None {
    raise InvalidLedger(
      message="the evidence \{evidence.evidence_id} has no source reference, analyzer record, artifact or witness",
    )
  }
  let source_spans : Map[String, Unit] = Map([])
  for location in evidence.source_refs {
    if location.file.trim() == "" {
      raise InvalidLedger(
        message="the evidence \{evidence.evidence_id} cites an empty source path",
      )
    }
    let key = location.file +
      ":" +
      location.start_line.to_string() +
      ":" +
      location.start_col.to_string() +
      ":" +
      location.end_line.to_string() +
      ":" +
      location.end_col.to_string()
    if source_spans.contains(key) {
      raise InvalidLedger(
        message="the evidence \{evidence.evidence_id} cites \{key} twice",
      )
    }
    source_spans[key] = ()
  }
}

///|
fn append_evidence(
  state : LedgerState,
  payload : Json,
) -> Unit raise LedgerError {
  let evidence = evidence_of_json(payload)
  check_evidence(state, evidence)
  state.evidence[evidence.evidence_id] = evidence
  state.evidence_order.push(evidence.evidence_id)
}

///|
fn check_decision(
  state : LedgerState,
  decision : LedgerDecision,
) -> Unit raise LedgerError {
  if !state.claims.contains(decision.claim_id) {
    raise UnknownReference(
      message="the decision names an unknown claim \{decision.claim_id}",
    )
  }
  require_non_blank(decision.reason, "the reason of a decision")
  require_unique(decision.evidence_ids, "evidence id", "a decision")
  require_non_blank(decision.reviewer, "the reviewer of a decision")
  if decision.evidence_ids.length() == 0 && !(decision.judgment is Unknown) {
    raise InvalidLedger(
      message="a proven or refuted decision needs supporting evidence ids",
    )
  }
  let mut supports = 0
  let mut concrete_contradictions = 0
  for id in decision.evidence_ids {
    match state.evidence.get(id) {
      Some(record) => {
        if record.claim_id != decision.claim_id {
          raise UnknownReference(
            message="the evidence \{id} belongs to \{record.claim_id}, not \{decision.claim_id}",
          )
        }
        match record.relation {
          Supports => supports += 1
          Contradicts =>
            if record.counterexample is Some(_) ||
              record.source_refs.length() > 0 {
              concrete_contradictions += 1
            }
          Inconclusive => ()
        }
      }
      None =>
        raise UnknownReference(
          message="the decision names unknown evidence \{id}",
        )
    }
  }
  // A decision that cites a contradicting record cannot be `proven`: the
  // conflict is not resolved by a label. A `refuted` one may cite supporting
  // records next to its concrete contradiction; the query marks the conflict.
  if decision.judgment is Proven {
    for id in decision.evidence_ids {
      match state.evidence.get(id) {
        Some(record) =>
          if record.relation is Contradicts {
            raise InvalidLedger(
              message="a proven decision cites the contradicting record \{id}; decide unknown or refuted",
            )
          }
        None => ()
      }
    }
  }
  match decision.judgment {
    Proven =>
      if supports == 0 {
        raise InvalidLedger(
          message="a proven decision needs at least one supporting record",
        )
      }
    Refuted =>
      if concrete_contradictions == 0 {
        raise InvalidLedger(
          message="a refuted decision needs a concrete contradicting record",
        )
      }
    Unknown => ()
  }
}

///|
fn append_decision(
  state : LedgerState,
  payload : Json,
) -> Unit raise LedgerError {
  let decision = decision_of_json(payload)
  check_decision(state, decision)
  match state.decisions.get(decision.claim_id) {
    Some(list) => list.push(decision)
    None => state.decisions[decision.claim_id] = [decision]
  }
}

///|
/// The events of a ledger, in sequence, replayed into state.
pub fn replay(
  meta : LedgerMeta,
  events : Array[Json],
) -> LedgerState raise LedgerError {
  let state : LedgerState = {
    meta,
    events: [],
    annotations: Map([]),
    annotation_history: [],
    claims: Map([]),
    claim_order: [],
    evidence: Map([]),
    evidence_order: [],
    decisions: Map([]),
    decision_seq: Map([]),
  }
  let mut expected_seq = 1
  let mut previous : String? = None
  for json in events {
    let event = event_of_json(json)
    if event.seq != expected_seq {
      raise ChainBroken(
        message="expected sequence \{expected_seq}, found \{event.seq}",
        seq=event.seq,
      )
    }
    if event.prev != previous {
      raise ChainBroken(
        message="the previous event id does not match",
        seq=event.seq,
      )
    }
    if event.dataset_id != meta.dataset_id {
      raise StaleDataset(
        message="the event \{event.seq} names dataset \{event.dataset_id}",
      )
    }
    match event.kind {
      "annotation" => append_annotation(state, event.payload)
      "claim" => append_claim(state, event.payload)
      "evidence" => append_evidence(state, event.payload)
      "decision" => {
        append_decision(state, event.payload)
        match field_of(event.payload, "claim_id") {
          Some(Json::String(claim_id)) =>
            state.decision_seq[claim_id] = event.seq
          _ => ()
        }
      }
      other =>
        raise InvalidLedger(
          message="unknown event type \{other} at \{event.seq}",
        )
    }
    state.events.push(event)
    previous = Some(event.event_id)
    expected_seq += 1
  }
  state
}

///|
/// The next event in the chain. The payload is encoded before the id is
/// computed, so the id always names exactly what will be written.
pub fn next_event(
  state : LedgerState,
  kind : String,
  payload : Json,
) -> LedgerEvent {
  let seq = state.next_seq()
  let prev = state.head()
  let event_id = event_id_of(seq, prev, state.meta.dataset_id, kind, payload)
  {
    schema: event_schema,
    seq,
    prev,
    event_id,
    dataset_id: state.meta.dataset_id,
    kind,
    payload,
  }
}

///|
/// An annotation event, validated like a replayed one.
pub fn annotation_event(
  state : LedgerState,
  annotation : Annotation,
) -> LedgerEvent raise LedgerError {
  check_annotation(state, annotation)
  next_event(state, "annotation", annotation_json(annotation))
}

///|
/// A claim event, validated like a replayed one.
pub fn claim_event(
  state : LedgerState,
  claim : Claim,
) -> LedgerEvent raise LedgerError {
  check_claim(state, claim)
  next_event(state, "claim", claim_json(claim))
}

///|
/// An evidence event, validated like a replayed one.
pub fn evidence_event(
  state : LedgerState,
  evidence : LedgerEvidence,
) -> LedgerEvent raise LedgerError {
  check_evidence(state, evidence)
  next_event(state, "evidence", evidence_json(evidence))
}

///|
/// A decision event, validated like a replayed one.
pub fn decision_event(
  state : LedgerState,
  decision : LedgerDecision,
) -> LedgerEvent raise LedgerError {
  check_decision(state, decision)
  next_event(state, "decision", decision_json(decision))
}
