// Querying a ledger: candidates joined with investigation state and claims,
// plus claims that have no candidate. Selection is indexed once per replay,
// the order is candidate id then claim id, and the cursor is bound to the
// ledger head and the exact framed filter.

///|
/// What a ledger query selects.
pub struct LedgerQuery {
  state : InvestigationState?
  kind : ClaimKind?
  id : String?
  limit : Int32
  cursor : String?
  max_output_bytes : Int32?
}

///|
pub fn LedgerQuery::new(
  state~ : InvestigationState?,
  kind~ : ClaimKind?,
  id~ : String?,
  limit~ : Int32,
  cursor~ : String?,
  max_output_bytes~ : Int32?,
) -> LedgerQuery {
  { state, kind, id, limit, cursor, max_output_bytes, }
}

///|
/// The canonical framing of a filter: every field is tagged with its presence,
/// so "no state filter" and "state = unexamined" can never share a digest and
/// no sentinel string can collide with a real id.
fn query_digest(query : LedgerQuery) -> String {
  let buffer = StringBuilder()
  let part = (tag : String, value : String) => {
    buffer.write_string(tag)
    buffer.write_char('=')
    buffer.write_string(value.length().to_string())
    buffer.write_char(':')
    buffer.write_string(value)
    buffer.write_char('\n')
  }
  match query.state {
    Some(value) => part("state", value.text())
    None => buffer.write_string("state?\n")
  }
  match query.kind {
    Some(value) => part("kind", value.text())
    None => buffer.write_string("kind?\n")
  }
  match query.id {
    Some(value) => part("id", value)
    None => buffer.write_string("id?\n")
  }
  digest(buffer.to_string())
}

///|
/// A decision as a query shows it. The judgment is an agent-submitted review
/// record, so it carries that provenance explicitly; it is never a machine
/// proof of the claim.
fn decision_json_value(
  decision : LedgerDecision,
  seq : Int32?,
  state : LedgerState,
) -> Json {
  let mut supports = false
  let mut contradicts = false
  for id in decision.evidence_ids {
    match state.evidence.get(id) {
      Some(record) =>
        match record.relation {
          Supports => supports = true
          Contradicts => contradicts = true
          Inconclusive => ()
        }
      None => ()
    }
  }
  {
    "judgment": decision.judgment.text(),
    "reviewed_claim_judgment": {
      "judgment": decision.judgment.text(),
      "provenance": "agent_submitted",
      // Supporting and contradicting records were both cited: the judgment is
      // the reviewer's, not a machine conclusion.
      "cited_evidence_conflict": supports && contradicts,
    },
    "disposition": decision.disposition.text(),
    "reason": decision.reason,
    "reviewer": decision.reviewer,
    "evidence_ids": decision.evidence_ids.map(Json::string),
    "seq": match seq {
      Some(value) => Json::number(value.to_double())
      None => Json::null()
    },
  }
}

///|
/// One claim as a record shows it: its own latest decision, locations and
/// identity. Source-only and linked claims share this projection.
fn claim_projection(claim : Claim, state : LedgerState) -> Json {
  let decision = state.latest_decision(claim.claim_id)
  let latest : Json = match decision {
    Some(value) =>
      decision_json_value(value, state.decision_seq.get(claim.claim_id), state)
    None => Json::null()
  }
  let locations : Array[Json] = []
  for location in claim.locations {
    locations.push(location_json(location))
  }
  let evidence_ids : Array[String] = []
  for id in state.evidence_order {
    match state.evidence.get(id) {
      Some(record) =>
        if record.claim_id == claim.claim_id {
          evidence_ids.push(id)
        }
      None => ()
    }
  }
  {
    "claim_id": claim.claim_id,
    "kind": claim.kind.text(),
    "proposition": claim.proposition,
    "root_cause_key": claim.root_cause_key,
    "locations": locations,
    "candidate_ids": claim.candidate_ids.map(Json::string),
    "evidence_count": evidence_ids.length(),
    "evidence_refs": evidence_ids.map(Json::string),
    "latest_decision": latest,
  }
}

///|
/// The index built once per replay: candidate -> ordered claim ids, and the
/// claims that name no candidate.
priv struct LedgerIndex {
  by_candidate : Map[String, Array[String]]
  source_only : Array[String]
}

///|
fn build_index(state : LedgerState) -> LedgerIndex {
  let by_candidate : Map[String, Array[String]] = Map([])
  let source_only : Array[String] = []
  for claim_id in state.claim_order {
    match state.claims.get(claim_id) {
      Some(claim) =>
        if claim.candidate_ids.length() == 0 {
          source_only.push(claim_id)
        } else {
          for candidate in claim.candidate_ids {
            match by_candidate.get(candidate) {
              Some(list) => list.push(claim_id)
              None => by_candidate[candidate] = [claim_id]
            }
          }
        }
      None => ()
    }
  }
  { by_candidate, source_only, }
}

///|
/// The claims of one candidate that survive the kind filter, in claim order.
fn linked_claims(
  index : LedgerIndex,
  state : LedgerState,
  candidate : String,
  query : LedgerQuery,
) -> Array[String] {
  let out : Array[String] = []
  match index.by_candidate.get(candidate) {
    Some(ids) =>
      for id in ids {
        match state.claims.get(id) {
          Some(claim) =>
            match query.kind {
              Some(kind) => if claim.kind == kind { out.push(id) }
              None => out.push(id)
            }
          None => ()
        }
      }
    None => ()
  }
  out
}

///|
/// Whether a source-only claim row is selected.
fn source_claim_matches(
  state : LedgerState,
  query : LedgerQuery,
  claim_id : String,
) -> Bool {
  match state.claims.get(claim_id) {
    Some(claim) => {
      let kind_ok = match query.kind {
        Some(kind) => claim.kind == kind
        None => true
      }
      let id_ok = match query.id {
        Some(wanted) => wanted == claim_id
        None => true
      }
      kind_ok && id_ok
    }
    None => false
  }
}

///|
/// The latest decision among the claims of a candidate, with the claim that
/// made it. It is a claim-level record, never an aggregate judgment about the
/// candidate.
fn latest_claim_decision(
  state : LedgerState,
  claim_ids : Array[String],
) -> Json {
  let mut best_seq = -1
  let mut best_claim = ""
  let mut best : LedgerDecision? = None
  for claim_id in claim_ids {
    match state.decision_seq.get(claim_id) {
      Some(seq) =>
        if seq > best_seq {
          best_seq = seq
          best_claim = claim_id
          best = state.latest_decision(claim_id)
        }
      None => ()
    }
  }
  match best {
    Some(decision) => {
      let m : Map[String, Json] = Map([])
      m["claim_id"] = Json::string(best_claim)
      m["decision"] = decision_json_value(decision, Some(best_seq), state)
      Json::object(m)
    }
    None => Json::null()
  }
}

///|
fn candidate_record(
  state : LedgerState,
  candidate : String,
  claim_ids : Array[String],
  projected : Array[String]?,
) -> Json {
  let shown = match projected {
    Some(value) => value
    None => claim_ids
  }
  let claims : Array[Json] = []
  for claim_id in shown {
    match state.claims.get(claim_id) {
      Some(claim) => claims.push(claim_projection(claim, state))
      None => ()
    }
  }
  let annotation = state.annotation_of(candidate)
  let record : Map[String, Json] = Map([])
  record["type"] = Json::string("candidate")
  record["id"] = Json::string(candidate)
  record["state"] = Json::string(state.state_of(candidate).text())
  match annotation {
    Some(value) => record["note"] = Json::string(value.note)
    None => record["note"] = Json::null()
  }
  record["claims"] = Json::array(claims)
  record["latest_claim_decision"] = latest_claim_decision(state, claim_ids)
  Json::object(record)
}

///|
fn source_claim_record(claim : Claim, state : LedgerState) -> Json {
  let record : Map[String, Json] = Map([])
  record["type"] = Json::string("claim")
  record["id"] = Json::string(claim.claim_id)
  record["claim"] = claim_projection(claim, state)
  Json::object(record)
}

///|
fn cursor_head(state : LedgerState) -> String {
  match state.head() {
    Some(head) => head
    None => "genesis"
  }
}

///|
fn parse_cursor(
  cursor : String,
  head : String,
  dataset : String,
  query : LedgerQuery,
) -> Int32 raise LedgerError {
  let parts = cursor.split(":").collect()
  match parts {
    [version, cursor_head, cursor_dataset, cursor_digest, offset] => {
      if version != "v1" {
        raise InvalidLedger(message="unknown cursor version \{version}")
      }
      if cursor_head != head {
        raise InvalidLedger(
          message="the cursor was made at ledger head \{cursor_head}, the head is \{head}",
        )
      }
      if cursor_dataset != dataset {
        raise InvalidLedger(message="the cursor names another dataset")
      }
      if cursor_digest != query_digest(query) {
        raise InvalidLedger(message="the cursor was made with other filters")
      }
      match parse_offset(offset) {
        Some(value) if value >= 0 => value
        _ => raise InvalidLedger(message="bad cursor offset \{offset}")
      }
    }
    _ =>
      raise InvalidLedger(
        message="expected v1:<head>:<dataset>:<filter>:<offset>",
      )
  }
}

///|
fn parse_offset(text : StringView) -> Int32? {
  if text.length() == 0 || text.length() > 10 {
    return None
  }
  let mut value = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    let digit = c.to_int() - '0'.to_int()
    if value > (2147483647 - digit) / 10 {
      return None
    }
    value = value * 10 + digit
  }
  Some(value)
}

///|
/// One bounded page of the ledger: candidate records first, then claims that
/// name no candidate.
///
/// Selection:
/// - `--state` compares the candidate's investigation state; it excludes every
///   source-only claim row, which has no candidate state.
/// - `--kind` keeps candidate rows with at least one link of that kind and
///   shows only those claims; a source-only claim matches on its own kind.
/// - `--id` is exact: a candidate id selects that candidate, a claim id selects
///   the candidate rows that link it (projected to that claim) or the
///   source-only claim, and an id that names both is refused as ambiguous.
pub fn query_ledger(
  state : LedgerState,
  candidates : Array[String],
  query : LedgerQuery,
  dataset : String,
) -> Json raise LedgerError {
  if query.limit <= 0 {
    raise InvalidLedger(message="--limit must be at least 1")
  }
  match query.max_output_bytes {
    Some(budget) if budget <= 0 =>
      raise BudgetTooSmall(message="--max-output-bytes must be positive")
    _ => ()
  }
  let index = build_index(state)
  match query.id {
    Some(wanted) =>
      if candidates.contains(wanted) && state.claims.contains(wanted) {
        raise InvalidLedger(
          message="the id \{wanted} names both a candidate and a claim",
        )
      }
    None => ()
  }
  let head = cursor_head(state)
  let offset = match query.cursor {
    Some(value) => parse_cursor(value, head, dataset, query)
    None => 0
  }
  let selected_candidates : Array[(String, Array[String]?)] = []
  let sorted = candidates.copy()
  sorted.sort()
  for candidate in sorted {
    match query.state {
      Some(wanted) => if state.state_of(candidate) != wanted { continue }
      None => ()
    }
    let linked = linked_claims(index, state, candidate, query)
    let projection : Array[String]? = match query.id {
      Some(wanted) =>
        if wanted == candidate {
          None
        } else if linked.contains(wanted) {
          Some([wanted])
        } else {
          continue
        }
      None =>
        if query.kind is Some(_) && linked.length() == 0 {
          continue
        } else {
          None
        }
    }
    selected_candidates.push((candidate, projection))
  }
  let selected_claims : Array[String] = []
  let source_ids = index.source_only.copy()
  source_ids.sort()
  for claim_id in source_ids {
    // A state filter is about candidates; a claim without one is never guessed
    // into a state.
    if query.state is Some(_) {
      continue
    }
    if source_claim_matches(state, query, claim_id) {
      selected_claims.push(claim_id)
    }
  }
  let total = selected_candidates.length() + selected_claims.length()
  match query.id {
    Some(wanted) =>
      if total == 0 {
        raise NotFound(message="no candidate or claim has the id \{wanted}")
      }
    None => ()
  }
  let start = if offset > total { total } else { offset }
  let mut limit = query.limit
  let remaining = total - start
  if limit > remaining {
    limit = remaining
  }
  let mut n = limit
  while n >= 0 {
    let items : Array[Json] = []
    let mut i = start
    while i < start + n && i < total {
      if i < selected_candidates.length() {
        let (candidate, projected) = selected_candidates[i]
        let linked = linked_claims(index, state, candidate, query)
        items.push(candidate_record(state, candidate, linked, projected))
      } else {
        let claim_id = selected_claims[i - selected_candidates.length()]
        match state.claims.get(claim_id) {
          Some(claim) => items.push(source_claim_record(claim, state))
          None => ()
        }
      }
      i += 1
    }
    let next = start + n
    let page : Map[String, Json] = Map([])
    page["schema"] = Json::string("rille.ledger-query/1")
    page["dataset"] = Json::string(dataset)
    page["ledger_head"] = Json::string(head)
    page["total"] = Json::number(total.to_double())
    page["returned"] = Json::number(items.length().to_double())
    page["offset"] = Json::number(start.to_double())
    page["limit"] = Json::number(n.to_double())
    page["truncated"] = Json::boolean(next < total)
    if next < total {
      page["next_cursor"] = Json::string(
        "v1:\{head}:\{dataset}:\{query_digest(query)}:\{next}",
      )
    }
    page["records"] = Json::array(items)
    let document = Json::object(page)
    match query.max_output_bytes {
      None => return document
      Some(budget) =>
        if document_bytes(document) <= budget {
          if n == 0 && start < total {
            raise BudgetTooSmall(
              message="the next record does not fit max_output_bytes=" +
                budget.to_string(),
            )
          }
          return document
        }
    }
    n -= 1
  }
  raise BudgetTooSmall(
    message="no ledger page fits max_output_bytes=" +
      query.max_output_bytes.unwrap_or(0).to_string(),
  )
}
