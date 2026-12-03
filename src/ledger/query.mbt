// Querying a ledger: candidates joined with investigation state and claim
// references, plus claims that have no candidate. The order is candidate id,
// then claim id, and the cursor is bound to the ledger head.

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
fn query_digest(query : LedgerQuery) -> String {
  let buffer = StringBuilder()
  buffer.write_string(
    match query.state {
      Some(state) => state.text()
      None => "-"
    },
  )
  buffer.write_char('\n')
  buffer.write_string(
    match query.kind {
      Some(kind) => kind.text()
      None => "-"
    },
  )
  buffer.write_char('\n')
  buffer.write_string(query.id.unwrap_or("-"))
  digest(buffer.to_string())
}

///|
/// A decision as a query shows it. The judgment is an agent-submitted review
/// record, so it carries that provenance explicitly; it is never a machine
/// proof of the claim.
fn decision_json_value(decision : LedgerDecision) -> Json {
  {
    "judgment": decision.judgment.text(),
    "reviewed_claim_judgment": {
      "judgment": decision.judgment.text(),
      "provenance": "agent_submitted",
    },
    "disposition": decision.disposition.text(),
    "reason": decision.reason,
    "reviewer": decision.reviewer,
    "evidence_ids": decision.evidence_ids.map(Json::string),
  }
}

///|
fn claim_record(claim : Claim, state : LedgerState) -> Json {
  let latest : Json = match state.latest_decision(claim.claim_id) {
    Some(decision) => decision_json_value(decision)
    None => Json::null()
  }
  {
    "claim_id": claim.claim_id,
    "kind": claim.kind.text(),
    "proposition": claim.proposition,
    "root_cause_key": claim.root_cause_key,
    "candidate_ids": claim.candidate_ids.map(Json::string),
    "evidence_count": claim_evidence_count(claim.claim_id, state),
    "latest_decision": latest,
  }
}

///|
fn claim_evidence_count(claim_id : String, state : LedgerState) -> Int32 {
  let mut count = 0
  for id in state.evidence_order {
    match state.evidence.get(id) {
      Some(record) => if record.claim_id == claim_id { count += 1 }
      None => ()
    }
  }
  count
}

///|
fn candidate_record(candidate : String, state : LedgerState) -> Json {
  let claims = state.claims_for(candidate)
  let claim_jsons : Array[Json] = []
  let mut latest : LedgerDecision? = None
  let mut latest_seq = -1
  for claim in claims {
    claim_jsons.push(claim_record(claim, state))
    match state.decision_seq.get(claim.claim_id) {
      Some(seq) =>
        if seq > latest_seq {
          latest_seq = seq
          latest = state.latest_decision(claim.claim_id)
        }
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
  record["claims"] = Json::array(claim_jsons)
  record["latest_decision"] = match latest {
    Some(decision) => decision_json_value(decision)
    None => Json::null()
  }
  Json::object(record)
}

///|
fn source_claim_record(claim : Claim, state : LedgerState) -> Json {
  let locations : Array[Json] = []
  for location in claim.locations {
    locations.push(location_json(location))
  }
  let record : Map[String, Json] = Map([])
  record["type"] = Json::string("claim")
  record["id"] = Json::string(claim.claim_id)
  record["kind"] = Json::string(claim.kind.text())
  record["proposition"] = Json::string(claim.proposition)
  record["locations"] = Json::array(locations)
  record["evidence_count"] = Json::number(
    claim_evidence_count(claim.claim_id, state).to_double(),
  )
  record["latest_decision"] = match state.latest_decision(claim.claim_id) {
    Some(decision) => decision_json_value(decision)
    None => Json::null()
  }
  Json::object(record)
}

///|
fn record_matches(record : Json, query : LedgerQuery) -> Bool {
  match field_of(record, "id") {
    Some(Json::String(id)) =>
      match query.id {
        Some(wanted) => id == wanted
        None => true
      }
    _ => false
  }
}

///|
/// Whether a claim record is selected: by its own id, by a candidate link, by
/// kind, and by the state filter (which only constrains candidates).
fn claim_matches(claim : Claim, query : LedgerQuery) -> Bool {
  match query.kind {
    Some(kind) => if claim.kind != kind { return false }
    None => ()
  }
  match query.id {
    Some(wanted) =>
      if claim.claim_id != wanted && !claim.candidate_ids.contains(wanted) {
        return false
      }
    None => ()
  }
  match query.state {
    // A claim without a candidate is not a candidate state, so a state filter
    // excludes it; it is never guessed into one.
    Some(_) => claim.candidate_ids.length() == 0
    None => true
  }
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
/// name no candidate. Nothing is inferred from a display name.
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
  let head = cursor_head(state)
  let offset = match query.cursor {
    Some(value) => parse_cursor(value, head, dataset, query)
    None => 0
  }
  let records : Array[Json] = []
  let sorted = candidates.copy()
  sorted.sort()
  for candidate in sorted {
    match query.state {
      Some(wanted) => if state.state_of(candidate) != wanted { continue }
      None => ()
    }
    let record = candidate_record(candidate, state)
    if record_matches(record, query) {
      records.push(record)
    }
  }
  let claim_ids = state.claim_order.copy()
  claim_ids.sort()
  for claim_id in claim_ids {
    match state.claims.get(claim_id) {
      Some(claim) =>
        if claim.candidate_ids.length() == 0 && claim_matches(claim, query) {
          records.push(source_claim_record(claim, state))
        }
      None => ()
    }
  }
  let total = records.length()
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
      items.push(records[i])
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
