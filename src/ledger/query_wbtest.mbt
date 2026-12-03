// The ledger query: exact filters, indexed selection, claim-level provenance
// and bounded paging. These tests build ledger state directly, so a filter can
// be checked against an independent expectation without a dataset.

///|
fn lq_state() -> LedgerState {
  {
    meta: LedgerMeta::new(
      schema=ledger_schema,
      dataset_id="dataset-x",
      source_snapshot_id="snapshot-x",
      analysis_key="analysis-x",
    ),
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
}

///|
fn lq_location() -> LedgerLocation {
  { file: "src/a.mbt", start_line: 1, start_col: 0, end_line: 1, end_col: 1, }
}

///|
fn lq_claim(
  state : LedgerState,
  claim_id : String,
  candidates : Array[String],
  kind : ClaimKind,
) -> Unit {
  state.claims[claim_id] = {
    claim_id,
    candidate_ids: candidates,
    root_cause_key: "root-" + claim_id,
    kind,
    proposition: "proposition of " + claim_id,
    locations: [lq_location()],
    assumptions: [],
    target_restrictions: [],
    contract_refs: [],
    would_change_my_mind: "a counterexample",
    proposed_remedy: None,
  }
  state.claim_order.push(claim_id)
}

///|
fn lq_evidence(
  state : LedgerState,
  evidence_id : String,
  claim_id : String,
  relation : EvidenceRelation,
) -> Unit {
  state.evidence[evidence_id] = {
    claim_id,
    evidence_id,
    evidence_method: SourceRead,
    relation,
    statement: "statement of " + evidence_id,
    artifacts: [],
    analyzer_evidence_ids: [],
    source_refs: [lq_location()],
    limitations: [],
    counterexample: None,
  }
  state.evidence_order.push(evidence_id)
}

///|
fn lq_decision(
  state : LedgerState,
  claim_id : String,
  judgment : ClaimJudgment,
  evidence_id : String,
  seq : Int32,
) -> Unit {
  let decision : LedgerDecision = {
    claim_id,
    judgment,
    disposition: NoChange,
    evidence_ids: [evidence_id],
    reason: "reviewed",
    reviewer: "maintainer",
  }
  match state.decisions.get(claim_id) {
    Some(list) => list.push(decision)
    None => state.decisions[claim_id] = [decision]
  }
  state.decision_seq[claim_id] = seq
}

///|
fn lq_annotate(
  state : LedgerState,
  candidate : String,
  investigation : InvestigationState,
) -> Unit {
  state.annotations[candidate] = { candidate, state: investigation, note: "", }
}

///|
fn lq_query(
  state : LedgerState,
  candidates : Array[String],
  state_filter : InvestigationState?,
  kind : ClaimKind?,
  id : String?,
  limit : Int32,
  budget : Int32?,
) -> Json raise LedgerError {
  let query = LedgerQuery::new(
    state=state_filter,
    kind~,
    id~,
    limit~,
    cursor=None,
    max_output_bytes=budget,
  )
  query_ledger(state, candidates, query, "dataset-x")
}

///|
fn lq_records(page : Json) -> Array[Json] {
  match json_field(page, "records") {
    Some(Json::Array(items)) => items
    _ => []
  }
}

///|
fn lq_string(json : Json, key : String) -> String {
  match json_field(json, key) {
    Some(Json::String(text)) => text
    _ => ""
  }
}

///|
fn lq_number(json : Json, key : String) -> Int32 {
  match json_field(json, key) {
    Some(Json::Number(value, ..)) => value.to_int()
    _ => -1
  }
}

///|
/// The claim ids a candidate record shows.
fn lq_claim_ids(record : Json) -> Array[String] {
  let out : Array[String] = []
  match json_field(record, "claims") {
    Some(Json::Array(items)) =>
      for item in items {
        out.push(lq_string(item, "claim_id"))
      }
    _ => ()
  }
  out
}

///|
// oracle: A
test "ledger query: a kind filter keeps only that claim and its rows" {
  let state = lq_state()
  lq_claim(state, "claim-perf", ["cand-a"], Performance)
  lq_claim(state, "claim-correct", ["cand-a"], Correctness)
  lq_claim(state, "claim-source", [], Duplication)
  lq_annotate(state, "cand-a", Investigating)
  let all = lq_query(state, ["cand-a"], None, None, None, 20, None)
  assert_eq(lq_number(all, "total"), 2)
  let correctness = lq_query(
    state,
    ["cand-a"],
    None,
    Some(Correctness),
    None,
    20,
    None,
  )
  let records = lq_records(correctness)
  assert_eq(records.length(), 1)
  assert_eq(lq_claim_ids(records[0]), ["claim-correct"])
  let performance = lq_query(
    state,
    ["cand-a"],
    None,
    Some(Performance),
    None,
    20,
    None,
  )
  assert_eq(lq_claim_ids(lq_records(performance)[0]), ["claim-perf"])
  // The source-only claim matches its own kind and is absent from the others.
  let duplication = lq_query(
    state,
    ["cand-a"],
    None,
    Some(Duplication),
    None,
    20,
    None,
  )
  let only_source = lq_records(duplication)
  assert_eq(only_source.length(), 1)
  assert_eq(lq_string(only_source[0], "type"), "claim")
  assert_eq(lq_string(only_source[0], "id"), "claim-source")
}

///|
// oracle: A
test "ledger query: a state filter excludes source-only claims" {
  let state = lq_state()
  lq_claim(state, "claim-linked", ["cand-a"], Correctness)
  lq_claim(state, "claim-source", [], Correctness)
  lq_annotate(state, "cand-a", Examined)
  lq_annotate(state, "cand-b", Investigating)
  let examined = lq_query(
    state,
    ["cand-a", "cand-b"],
    Some(Examined),
    None,
    None,
    20,
    None,
  )
  let records = lq_records(examined)
  assert_eq(records.length(), 1)
  assert_eq(lq_string(records[0], "id"), "cand-a")
  let unexamined = lq_query(
    state,
    ["cand-a", "cand-b"],
    Some(Unexamined),
    None,
    None,
    20,
    None,
  )
  // cand-b is investigating, not unexamined, and the source claim has no state.
  assert_eq(lq_number(unexamined, "total"), 0)
  // Without a state filter the source-only claim is visible again.
  let all = lq_query(state, ["cand-a", "cand-b"], None, None, None, 20, None)
  assert_eq(lq_number(all, "total"), 3)
}

///|
// oracle: A
test "ledger query: an id selects a candidate, a linked claim or a source claim" {
  let state = lq_state()
  lq_claim(state, "claim-one", ["cand-a"], Correctness)
  lq_claim(state, "claim-two", ["cand-a"], Performance)
  lq_claim(state, "claim-source", [], Documentation)
  let by_candidate = lq_records(
    lq_query(state, ["cand-a"], None, None, Some("cand-a"), 20, None),
  )
  assert_eq(by_candidate.length(), 1)
  assert_eq(lq_claim_ids(by_candidate[0]), ["claim-one", "claim-two"])
  let by_claim = lq_records(
    lq_query(state, ["cand-a"], None, None, Some("claim-two"), 20, None),
  )
  assert_eq(by_claim.length(), 1)
  assert_eq(lq_claim_ids(by_claim[0]), ["claim-two"])
  let source = lq_records(
    lq_query(state, ["cand-a"], None, None, Some("claim-source"), 20, None),
  )
  assert_eq(source.length(), 1)
  assert_eq(lq_string(source[0], "type"), "claim")
  let refused = try {
    ignore(lq_query(state, ["cand-a"], None, None, Some("nope"), 20, None))
    false
  } catch {
    NotFound(_) => true
    _ => false
  }
  assert_true(refused)
}

///|
// oracle: A
test "ledger query: an ambiguous id is refused" {
  let state = lq_state()
  lq_claim(state, "cand-a", ["cand-a"], Correctness)
  let refused = try {
    ignore(lq_query(state, ["cand-a"], None, None, Some("cand-a"), 20, None))
    false
  } catch {
    InvalidLedger(_) => true
    _ => false
  }
  assert_true(refused)
}

///|
// oracle: A
test "ledger query: two claim judgments never become candidate correctness" {
  let state = lq_state()
  lq_claim(state, "claim-one", ["cand-a"], Correctness)
  lq_claim(state, "claim-two", ["cand-a"], Performance)
  lq_evidence(state, "ev-one", "claim-one", Supports)
  lq_evidence(state, "ev-two", "claim-two", Contradicts)
  lq_decision(state, "claim-one", Proven, "ev-one", 3)
  lq_decision(state, "claim-two", Refuted, "ev-two", 5)
  let records = lq_records(
    lq_query(state, ["cand-a"], None, None, None, 20, None),
  )
  let record = records[0]
  // The candidate carries the latest claim-level decision, named by claim.
  match json_field(record, "latest_claim_decision") {
    Some(latest) => {
      assert_eq(lq_string(latest, "claim_id"), "claim-two")
      let decision = json_field(latest, "decision").unwrap_or(Json::null())
      assert_eq(lq_string(decision, "judgment"), "refuted")
      assert_eq(lq_number(decision, "seq"), 5)
      assert_true(json_field(decision, "reviewed_claim_judgment") is Some(_))
    }
    _ => fail("no latest claim decision")
  }
  // There is no aggregate judgment field on the candidate.
  assert_true(json_field(record, "judgment") is None)
  match json_field(record, "claims") {
    Some(Json::Array(items)) => {
      assert_eq(items.length(), 2)
      assert_eq(lq_string(items[0], "claim_id"), "claim-one")
      let first = json_field(items[0], "latest_decision").unwrap_or(
        Json::null(),
      )
      assert_eq(lq_string(first, "judgment"), "proven")
      let second = json_field(items[1], "latest_decision").unwrap_or(
        Json::null(),
      )
      assert_eq(lq_string(second, "judgment"), "refuted")
    }
    _ => fail("no claims")
  }
}

///|
// oracle: A
test "ledger query: cursors bind to head, dataset and the exact filter" {
  let state = lq_state()
  lq_claim(state, "claim-one", ["cand-a"], Correctness)
  lq_annotate(state, "cand-a", Examined)
  lq_annotate(state, "cand-b", Examined)
  let query = LedgerQuery::new(
    state=None,
    kind=None,
    id=None,
    limit=1,
    cursor=None,
    max_output_bytes=None,
  )
  let page = query_ledger(state, ["cand-a", "cand-b"], query, "dataset-x")
  let cursor = lq_string(page, "next_cursor")
  assert_true(cursor != "")
  let resumed = query_ledger(
    state,
    ["cand-a", "cand-b"],
    LedgerQuery::new(
      state=None,
      kind=None,
      id=None,
      limit=1,
      cursor=Some(cursor),
      max_output_bytes=None,
    ),
    "dataset-x",
  )
  assert_eq(lq_number(resumed, "offset"), 1)
  let other_filter = try {
    ignore(
      query_ledger(
        state,
        ["cand-a", "cand-b"],
        LedgerQuery::new(
          state=Some(Examined),
          kind=None,
          id=None,
          limit=1,
          cursor=Some(cursor),
          max_output_bytes=None,
        ),
        "dataset-x",
      ),
    )
    false
  } catch {
    InvalidLedger(_) => true
    _ => false
  }
  assert_true(other_filter)
  let other_dataset = try {
    ignore(
      query_ledger(
        state,
        ["cand-a", "cand-b"],
        LedgerQuery::new(
          state=None,
          kind=None,
          id=None,
          limit=1,
          cursor=Some(cursor),
          max_output_bytes=None,
        ),
        "dataset-y",
      ),
    )
    false
  } catch {
    InvalidLedger(_) => true
    _ => false
  }
  assert_true(other_dataset)
}

///|
// oracle: A
test "ledger query: the page respects the byte budget" {
  let state = lq_state()
  lq_claim(state, "claim-one", ["cand-a"], Correctness)
  lq_claim(state, "claim-two", ["cand-b"], Correctness)
  // A page that does not fit shrinks instead of skipping records, and every
  // successful page stays inside the budget.
  let exact_page = lq_query(
    state,
    ["cand-a", "cand-b"],
    None,
    None,
    None,
    20,
    None,
  )
  let exact = document_bytes(exact_page)
  let shrunk = lq_query(
    state,
    ["cand-a", "cand-b"],
    None,
    None,
    None,
    20,
    Some(exact - 1),
  )
  assert_true(document_bytes(shrunk) <= exact - 1)
  assert_true(lq_number(shrunk, "returned") < 2)
  // A budget below even the envelope of a page is an explicit error.
  let empty_page = lq_query(
    state,
    ["cand-a", "cand-b"],
    None,
    None,
    None,
    20,
    None,
  )
  let floor = document_bytes(empty_page)
  let tiny = try {
    ignore(
      lq_query(state, ["cand-a", "cand-b"], None, None, None, 20, Some(10)),
    )
    false
  } catch {
    BudgetTooSmall(_) => true
    _ => false
  }
  assert_true(tiny)
  ignore(floor)
}

///|
// oracle: A
test "ledger query: a thousand candidates are paged without losing records" {
  let state = lq_state()
  let candidates : Array[String] = []
  let mut i = 0
  while i < 1000 {
    let candidate = "cand-" + i.to_string()
    candidates.push(candidate)
    // Every second candidate carries one claim.
    if i % 2 == 0 {
      lq_claim(state, "claim-" + i.to_string(), [candidate], Correctness)
    }
    i += 1
  }
  let page = lq_query(state, candidates, None, None, None, 2000, None)
  assert_eq(lq_number(page, "total"), 1000)
  assert_eq(lq_number(page, "returned"), 1000)
  let records = lq_records(page)
  // The reference count: candidate rows, 500 of them with one claim.
  let mut with_claims = 0
  for record in records {
    if lq_claim_ids(record).length() > 0 {
      with_claims += 1
    }
  }
  assert_eq(with_claims, 500)
  // Paging in tens concatenates to the same order.
  let seen : Array[String] = []
  let mut cursor : String? = None
  let mut rounds = 0
  while rounds < 200 {
    rounds += 1
    let query = LedgerQuery::new(
      state=None,
      kind=None,
      id=None,
      limit=10,
      cursor~,
      max_output_bytes=None,
    )
    let chunk = query_ledger(state, candidates, query, "dataset-x")
    for item in lq_records(chunk) {
      seen.push(lq_string(item, "id"))
    }
    match json_field(chunk, "next_cursor") {
      Some(Json::String(value)) => cursor = Some(value)
      _ => break
    }
  }
  assert_eq(seen.length(), 1000)
  assert_eq(seen[0], "cand-0")
  assert_eq(seen[999], "cand-999")
  assert_eq(rounds, 100)
}
