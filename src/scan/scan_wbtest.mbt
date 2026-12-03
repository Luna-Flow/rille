// Scoped scanning: a file scan resolves definitions from other files of the
// package, and `selected` restricts reporting without restricting resolution.

///|
fn scan_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn scan_repository() -> @inventory.Repository {
  let packages = [
    @inventory.RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files=[
        scan_file(
          "src/p/a.mbt", "pub fn entry(value : Int, threshold : Int) -> Int { helper(value, threshold) }\n",
        ),
        scan_file(
          "src/p/b.mbt", "pub fn helper(value : Int, threshold : Int) -> Int {\n  if value > threshold { return 1 }\n  if value > threshold { return 2 }\n  0\n}\n",
        ),
      ],
      unknown_targets=[],
    ),
  ]
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages~,
  )
}

///|
fn scan_producer() -> @graph.Producer {
  {
    name: "rille",
    version: "0.0.4-test",
    commit: @graph.Known("abc"),
    module_commit: @graph.Known("def"),
  }
}

///|
fn run_scoped_scan(findings : FindingScope) -> ScanResult raise {
  scan(
    scan_repository(),
    @inventory.Selection::new(packages=[], files=["src/p/a.mbt"], entries=[
      "entry",
    ]),
    profile=Profile::Structural,
    findings~,
    depth=1,
    producer=scan_producer(),
  )
}

///|
// oracle: A
test "a file scan resolves a callee from another file of the package" {
  let result = run_scoped_scan(FindingScope::Reachable)
  let entries = result.entries().collect()
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].status().text(), "complete")
  let graph = entries[0].graph().unwrap()
  assert_true(
    graph
    .nodes()
    .any(node => node.is_function() && node.site.function.name == "helper"),
  )
  assert_eq(result.accounting().violations(), [])
}

///|
// oracle: A
test "selected reporting does not restrict dependency resolution" {
  let selected = run_scoped_scan(FindingScope::Selected)
  let reachable = run_scoped_scan(FindingScope::Reachable)
  assert_eq(selected.findings().collect().length(), 0)
  assert_true(reachable.findings().collect().length() >= 1)
  let finding = reachable.findings().collect()[0]
  assert_eq(finding.rule_id(), "structural/repeated_condition_text")
  assert_eq(finding.occurrences().collect()[0].span().file, "src/p/b.mbt")
}
