// Compact pagination after the R2-4 rewrite: the page is built from the page
// window only, yet it must equal, byte for byte, the page the previous
// exhaustive algorithm produced for every budget.

///|
/// The previous algorithm, kept as an independent reference: project every
/// selected candidate, then shrink `n` from `limit` until the whole document
/// fits.
fn pr_reference_page(
  view : DatasetView,
  offset : Int32,
  limit : Int32,
  budget : Int32?,
  with_evidence : Bool,
  io : QueryIo,
) -> Json raise DatasetError {
  let filter = FindingFilter::none()
  let dataset = view.dataset_id()
  let selected = view.candidates.filter(c => candidate_matches(c, filter))
  selected.sort_by((a, b) => {
    let c = candidate_sort_key(a).compare(candidate_sort_key(b))
    if c != 0 {
      return c
    }
    candidate_id(a).compare(candidate_id(b))
  })
  let projected = selected.map(c => compact_of(view, c))
  let total = projected.length()
  let start = if offset > total { total } else { offset }
  let mut n = if limit > total - start { total - start } else { limit }
  while n >= 0 {
    let items : Array[Json] = []
    for i in start..<(start + n) {
      let summary = if with_evidence {
        Some(evidence_summary_of(view, projected[i], io))
      } else {
        None
      }
      items.push(compact_json(projected[i], summary))
    }
    let next = start + n
    let page : Map[String, Json] = Map([])
    page["schema"] = Json::string("rille.findings/2")
    page["dataset"] = Json::string(dataset)
    page["total"] = Json::number(total.to_double())
    page["returned"] = Json::number(items.length().to_double())
    page["offset"] = Json::number(start.to_double())
    page["limit"] = Json::number(n.to_double())
    page["truncated"] = Json::boolean(next < total)
    if next < total {
      page["next_cursor"] = Json::string(
        make_compact_cursor(dataset, filter, with_evidence, next),
      )
    }
    page["candidates"] = Json::array(items)
    page["detail"] = Json::string(
      "inspect --id <id> for occurrences and evidence",
    )
    let document = Json::object(page)
    match budget {
      None => return document
      Some(b) =>
        if serialized_length(document) <= b {
          if n == 0 && start < total {
            raise BudgetTooSmall(
              message="next",
              blocked=Some(projected[start].id),
            )
          }
          return document
        }
    }
    n -= 1
  }
  raise BudgetTooSmall(message="none", blocked=None)
}

///|
/// `count` candidates with Unicode names and summaries of varied length, one
/// evidence record each; candidate `wide` (if any) has a very long summary.
fn pr_fixture(
  count : Int32,
  wide : Int32?,
) -> (DatasetView, Map[String, String]) {
  let candidates : Array[Json] = []
  let evidence : Map[String, String] = Map([])
  for i in 0..<count {
    let id = "cand-" + (1000 + i).to_string()
    let name = "fünf_ü" + i.to_string()
    let site = cw_site("p", name, "body0")
    let occurrence = cw_occurrence(
      "entry-" + i.to_string(),
      "n",
      site,
      "p/ünï.mbt",
      i + 1,
      1,
      i + 2,
      3,
      name,
    )
    let candidate = cw_candidate(id, "r", [site], [occurrence], [
      Json::string("ev-" + i.to_string()),
    ])
    guard candidate is Json::Object(map) else { continue }
    let summary = if wide == Some(i) {
      "≠".repeat(4000)
    } else {
      "摘要 " + "é".repeat(i % 7) + " of " + id
    }
    map["summary"] = Json::string(summary)
    candidates.push(candidate)
    evidence["evidence/" + (1000 + i).to_string() + ".jsonl"] = cw_evidence(
        "ev-" + i.to_string(),
        id,
        "proposition",
        if i % 3 == 0 {
          "proven"
        } else {
          "unknown"
        },
        true,
      ).stringify() +
      "\n"
  }
  (cw_view(candidates, evidence, "evidence"), evidence)
}

///|
fn pr_outcome(action : () -> Json raise DatasetError) -> String {
  try action() catch {
    BudgetTooSmall(blocked~, ..) => "too-small:" + blocked.unwrap_or("none")
    e => "error:\{e}"
  } noraise {
    page => page.stringify()
  }
}

///|
fn pr_page(
  view : DatasetView,
  cursor : String?,
  limit : Int32,
  budget : Int32?,
  with_evidence : Bool,
  io : QueryIo,
) -> Json raise DatasetError {
  view.findings_compact(
    filter=FindingFilter::none(),
    limit~,
    cursor~,
    max_output_bytes=budget,
    with_evidence~,
    io~,
  )
}

///|
// oracle: B
test "compact paging: the window build equals the exhaustive reference for every budget" {
  let (view, evidence) = pr_fixture(12, None)
  for with_evidence in [false, true] {
    let full = pr_page(
      view,
      None,
      5,
      None,
      with_evidence,
      QueryIo::new(loader=cw_loader(evidence)),
    )
    let top = serialized_length(full) + 3
    for budget in 1..<top {
      let actual = pr_outcome(() => {
        pr_page(
          view,
          None,
          5,
          Some(budget),
          with_evidence,
          QueryIo::new(loader=cw_loader(evidence)),
        )
      })
      let expected = pr_outcome(() => {
        pr_reference_page(
          view,
          0,
          5,
          Some(budget),
          with_evidence,
          QueryIo::new(loader=cw_loader(evidence)),
        )
      })
      assert_eq(actual, expected, msg="budget \{budget}")
    }
  }
}

///|
// oracle: A
test "compact paging: ten or more pages return every id once, in order" {
  let (view, evidence) = pr_fixture(37, None)
  let budget = 2600
  let seen : Array[String] = []
  let mut cursor : String? = None
  let mut pages = 0
  while true {
    let io = QueryIo::new(loader=cw_loader(evidence))
    let page = pr_page(view, cursor, 4, Some(budget), true, io)
    let items = cw_items(page)
    assert_true(items.length() > 0)
    assert_true(serialized_length(page) <= budget)
    // Each attempted record is read once. While records remain past the
    // window, at most one record past the page is attempted; a window that
    // reaches the end may attempt all of it.
    assert_true(io.reads() >= items.length())
    if cw_number(page, "offset") + 4 < 37 {
      assert_true(io.reads() <= items.length() + 1, msg="page \{pages}")
    } else {
      assert_true(io.reads() <= 4)
    }
    for item in items {
      seen.push(cw_string(item, "id"))
    }
    pages += 1
    match json_string_field(page, "next_cursor") {
      Some(next) => cursor = Some(next)
      None => break
    }
  }
  assert_true(pages >= 10, msg="only \{pages} pages")
  let expected = Array::makei(37, i => "cand-" + (1000 + i).to_string())
  assert_eq(seen, expected)
}

///|
// oracle: A
test "compact paging: an oversized record is refused, never skipped" {
  let (view, evidence) = pr_fixture(8, Some(3))
  let budget = 3000
  // The first page stops before the wide record and points at it.
  let io = QueryIo::new(loader=cw_loader(evidence))
  let first = pr_page(view, None, 10, Some(budget), false, io)
  let ids = cw_items(first).map(item => cw_string(item, "id"))
  assert_eq(ids, ["cand-1000", "cand-1001", "cand-1002"])
  let next = json_string_field(first, "next_cursor")
  assert_true(next is Some(_))
  // The next page cannot hold it: the refusal names it.
  let blocked = pr_outcome(() => {
    pr_page(view, next, 10, Some(budget), false, QueryIo::none())
  })
  assert_eq(blocked, "too-small:cand-1003")
  // An oversized first record is refused the same way.
  let (wide_first, _) = pr_fixture(3, Some(0))
  assert_eq(
    pr_outcome(() => {
      pr_page(wide_first, None, 10, Some(budget), false, QueryIo::none())
    }),
    "too-small:cand-1000",
  )
}

///|
// oracle: A
test "compact paging: an unbounded page reads exactly its records, once" {
  let (view, evidence) = pr_fixture(9, None)
  let io = QueryIo::new(loader=cw_loader(evidence))
  let page = pr_page(view, None, 4, None, true, io)
  assert_eq(cw_items(page).length(), 4)
  assert_eq(io.reads(), 4)
  // A second page over the same invocation cache reads only new records.
  let next = json_string_field(page, "next_cursor")
  ignore(pr_page(view, next, 4, None, true, io))
  assert_eq(io.reads(), 8)
  ignore(pr_page(view, None, 4, None, true, io))
  assert_eq(io.reads(), 8)
}

///|
// oracle: A
test "compact paging: a cursor from another dataset or mode is stale" {
  let (view, evidence) = pr_fixture(6, None)
  let io = QueryIo::new(loader=cw_loader(evidence))
  let page = pr_page(view, None, 2, None, false, io)
  guard json_string_field(page, "next_cursor") is Some(cursor) else {
    fail("no next cursor")
  }
  // The same cursor with evidence requested is another listing.
  assert_true(
    cw_refused(() => ignore(pr_page(view, Some(cursor), 2, None, true, io))),
  )
  let other = DatasetView::new(
    manifest=cw_manifest("dataset-y", "evidence"),
    entries=[],
    candidates=view.candidates,
    diagnostics=[],
    statistics=Json::null(),
    evidence~,
    graphs=Map([]),
  )
  assert_true(
    cw_refused(() => ignore(pr_page(other, Some(cursor), 2, None, false, io))),
  )
}
