// Exact site ownership: a site belongs to the declaration whose body
// contains it, found from the function expansion that encloses it in the
// graph, never by looking a display name up in the inventory. Every expected
// value is written by hand from the fixture text.

///|
/// An inherent method and a trait impl with one display name, `T::check`,
/// in one file. Both repeat `alpha && beta`; in the method `alpha` and `beta` are typed
/// immutable Bool parameters, in the impl the parameters carry no written
/// type.
fn ownership_source() -> String {
  "struct T {}\n" +
  "trait Check {\n" +
  "  check(Self, Bool, Bool) -> Int\n" +
  "}\n" +
  "fn T::check(self : T, alpha : Bool, beta : Bool) -> Int {\n" +
  "  if alpha && beta { return 1 }\n" +
  "  if alpha && beta { return 2 }\n" +
  "  0\n" +
  "}\n" +
  "impl Check for T with check(self, alpha, beta) {\n" +
  "  if alpha && beta { return 1 }\n" +
  "  if alpha && beta { return 2 }\n" +
  "  0\n" +
  "}\n"
}

///|
fn ownership_scan(depth : Int32) -> ScanResult raise {
  scan(
    exact_repository([exact_file("src/p/a.mbt", ownership_source())]),
    @inventory.Selection::none(),
    profile=Profile::Structural,
    findings=FindingScope::Reachable,
    depth~,
    producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-a"),
      module_commit: @graph.Known("module-a"),
    },
  )
}

///|
fn ownership_outline(result : ScanResult) -> String {
  let lines : Array[String] = []
  for finding in result.findings() {
    if finding.rule_id() != "structural/repeated_condition_text" {
      continue
    }
    let owners = finding
      .sites()
      .map(anchor => {
        match anchor.declaration() {
          Some(id) => "\{id.kind().name()}@\{id.start_line()}"
          None => "unowned"
        }
      })
      .collect()
    lines.push(
      "\{owners.join(",")} occurrences=\{finding.occurrences().count()}",
    )
  }
  lines.join("\n")
}

///|
test "same-name method and impl in one file are two owned candidates" {
  inspect(
    ownership_outline(ownership_scan(0)),
    content=(
      #|method@5,method@5 occurrences=2
      #|impl@10,impl@10 occurrences=2
    ),
  )
}

///|
test "repeated expansions of one callee stay one owned candidate" {
  // `helper` is an entry and is expanded twice in `caller` at depth 1: the
  // three copies of its repeated condition are one candidate owned by
  // `helper`, with an occurrence for each copy of each site.
  let source =
    #|fn helper(alpha : Bool, beta : Bool) -> Int {
    #|  if alpha && beta { return 1 }
    #|  if alpha && beta { return 2 }
    #|  0
    #|}
    #|fn caller(alpha : Bool, beta : Bool) -> Int {
    #|  helper(alpha, beta) + helper(beta, alpha)
    #|}
  let result = scan(
    exact_repository([exact_file("src/p/a.mbt", source)]),
    @inventory.Selection::none(),
    profile=Profile::Structural,
    findings=FindingScope::Reachable,
    depth=1,
    producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-a"),
      module_commit: @graph.Known("module-a"),
    },
  )
  let lines : Array[String] = []
  for finding in result.findings() {
    if finding.rule_id() != "structural/repeated_condition_text" {
      continue
    }
    let owners = finding
      .sites()
      .map(anchor => {
        match anchor.declaration() {
          Some(id) => "\{id.display_name()}@\{id.start_line()}"
          None => "unowned"
        }
      })
      .collect()
    let entries = finding.occurrences().map(o => o.entry().name()).collect()
    lines.push("\{owners.join(",")} from \{entries.join(",")}")
  }
  inspect(
    lines.join("\n"),
    content="helper@1,helper@1 from caller,caller,caller,caller,helper,helper",
  )
}
