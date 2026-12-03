// Byte-bounded paging and lazy inspection: every page respects the budget,
// cursors enumerate the ordered candidate set exactly once, and an inspect
// plan names only the artifacts that view needs.

///|
fn pg_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn pg_function(name : String) -> String {
  "pub fn " +
  name +
  "(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
  "  if alpha_flag && beta_flag { return 1 }\n" +
  "  if alpha_flag && beta_flag { return 2 }\n" +
  "  0\n}\n"
}

///|
fn pg_dataset() -> Dataset raise {
  let functions = ["a", "b", "c", "d", "e"]
  let repository = @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=functions.map(name => {
          pg_file("src/p/" + name + ".mbt", pg_function(name))
        }),
        unknown_targets=[],
      ),
    ],
  )
  let scan = @scan.scan(
    repository,
    @inventory.Selection::none(),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4-review",
      commit: @graph.Known("abc"),
      module_commit: @graph.Known("def"),
    },
  )
  Dataset::build(scan)
}

///|
fn pg_id(candidate : Json) -> String {
  match json_field(candidate, "id") {
    Some(Json::String(value)) => value
    _ => ""
  }
}

///|
fn pg_cursor(document : Json) -> String? {
  match json_field(document, "next_cursor") {
    Some(Json::String(value)) => Some(value)
    _ => None
  }
}

///|
/// Follows cursors under one budget and returns every candidate id in order.
/// Fails the test if a page exceeds the budget, repeats an id or never ends.
fn pg_collect(
  view : DatasetView,
  limit : Int32,
  budget : Int32,
) -> Array[String] raise {
  let out : Array[String] = []
  let mut cursor : String? = None
  let mut rounds = 0
  while true {
    rounds += 1
    if rounds > 100 {
      fail("the cursor never reached the end")
    }
    let page = view.findings(
      filter=FindingFilter::none(),
      limit~,
      cursor~,
      max_output_bytes=Some(budget),
    )
    if serialized_length(page) > budget {
      fail("a page exceeded max_output_bytes")
    }
    for candidate in json_array_field(page, "candidates") {
      out.push(pg_id(candidate))
    }
    match pg_cursor(page) {
      Some(next) => cursor = Some(next)
      None => break
    }
  }
  out
}

///|
// oracle: A
test "every budget enumerates the same ordered candidates" {
  let dataset = pg_dataset()
  let view = ds_view(dataset)
  let reference = view.findings(
    filter=FindingFilter::none(),
    limit=100,
    cursor=None,
    max_output_bytes=None,
  )
  let all : Array[String] = []
  for candidate in json_array_field(reference, "candidates") {
    all.push(pg_id(candidate))
  }
  assert_true(all.length() >= 5)
  for budget in [4096, 2048, 1024] {
    let paged = pg_collect(view, 2, budget)
    assert_eq(paged, all)
  }
}

///|
// oracle: A
test "a cursor belongs to one dataset" {
  let first = ds_view(pg_dataset())
  let second = ds_view(Dataset::build(ds_scan()))
  let page = first.findings(
    filter=FindingFilter::none(),
    limit=1,
    cursor=None,
    max_output_bytes=None,
  )
  match pg_cursor(page) {
    Some(cursor) => {
      let rejected = try {
        ignore(
          second.findings(
            filter=FindingFilter::none(),
            limit=1,
            cursor=Some(cursor),
            max_output_bytes=None,
          ),
        )
        false
      } catch {
        DatasetError::StaleCursor(..) => true
        _ => false
      } noraise {
        _ => false
      }
      assert_true(rejected)
    }
    None => fail("expected a next cursor")
  }
}

///|
// oracle: A
test "an inspect plan names only the artifacts the view needs" {
  let dataset = pg_dataset()
  let view = ds_view(dataset)
  let candidate = dataset.candidates().collect()[0]
  let id = candidate.id().text()
  assert_eq(view.inspect_plan(id~, view="summary"), [])
  let evidence = view.inspect_plan(id~, view="evidence")
  assert_eq(evidence.length(), 1)
  assert_true(evidence[0].has_prefix("evidence/"))
  let graphs = view.inspect_plan(id~, view="graph")
  assert_true(graphs.length() >= 1)
  for path in graphs {
    assert_true(path.has_prefix("graphs/"))
  }
  // An unrelated artifact is never in a plan.
  for path in evidence + graphs {
    assert_true(path != "graphs/unrelated.json")
    assert_true(!path.has_prefix("evidence/unrelated"))
  }
  // A summary plan reads nothing at all, so a corrupt graph elsewhere cannot
  // affect it; the full validator is what rejects that dataset.
  let unknown = try {
    ignore(view.inspect_plan(id="cand-missing", view="summary"))
    false
  } catch {
    DatasetError::NotFound(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(unknown)
}

///|
/// Whether one inspect view raises `BudgetTooSmall` under a budget.
fn pg_expect_budget_error(
  view : DatasetView,
  id : String,
  view_name : String,
  max_nodes : Int32,
  budget : Int32,
) -> Bool {
  try {
    ignore(
      view.inspect(
        id~,
        view=view_name,
        max_nodes~,
        max_output_bytes=Some(budget),
      ),
    )
    false
  } catch {
    DatasetError::BudgetTooSmall(..) => true
    _ => false
  } noraise {
    _ => false
  }
}

///|
// oracle: B
test "every inspect view respects the byte budget" {
  let dataset = pg_dataset()
  let view = ds_view(dataset)
  let candidate = dataset.candidates().collect()[0]
  let id = candidate.id().text()
  for view_name in ["summary", "evidence", "graph"] {
    let full = view.inspect(
      id~,
      view=view_name,
      max_nodes=20,
      max_output_bytes=None,
    ) catch {
      e => fail("inspect failed: \{e}")
    }
    let length = serialized_length(full)
    assert_true(length > 0)
    let exact = view.inspect(
      id~,
      view=view_name,
      max_nodes=20,
      max_output_bytes=Some(length),
    ) catch {
      e => fail("a fitting budget was rejected: \{e}")
    }
    assert_true(serialized_length(exact) <= length)
    // One byte less is too small: the response is never silently truncated.
    assert_true(pg_expect_budget_error(view, id, view_name, 20, length - 1))
  }
}

///|
// oracle: B
test "a tiny inspect budget is an explicit error, never a truncated page" {
  let dataset = pg_dataset()
  let view = ds_view(dataset)
  let candidate = dataset.candidates().collect()[0]
  let id = candidate.id().text()
  for view_name in ["summary", "evidence", "graph"] {
    assert_true(pg_expect_budget_error(view, id, view_name, 20, 1))
  }
}

///|
/// Whether `check_inspect_budget` raises `BudgetTooSmall` under a budget.
fn pg_check_budget_raises(response : Json, budget : Int32) -> Bool {
  try {
    ignore(check_inspect_budget(response, Some(budget), "cand-x"))
    false
  } catch {
    DatasetError::BudgetTooSmall(..) => true
    _ => false
  } noraise {
    _ => false
  }
}

///|
// oracle: B
test "inspect byte budgets count UTF-8 bytes, not code units" {
  let m : Map[String, Json] = Map([])
  m["text"] = Json::string("éé")
  let response = Json::object(m)
  let length = serialized_length(response)
  assert_eq(length, @utf8.encode(response.stringify()).length() + 1)
  let accepted = check_inspect_budget(response, Some(length), "cand-x")
  assert_eq(accepted.stringify(), response.stringify())
  assert_true(pg_check_budget_raises(response, length - 1))
}
