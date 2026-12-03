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

///|
fn scope_repository(source : String) -> @inventory.Repository {
  let packages = [
    @inventory.RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files=[scan_file("src/p/a.mbt", source)],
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
// oracle: A
test "selected reporting respects function-level scope" {
  let source =
    #|pub fn entry(value : Int, threshold : Int) -> Int { other(value, threshold) }
    #|pub fn other(value : Int, threshold : Int) -> Int {
    #|  if value > threshold { return 1 }
    #|  if value > threshold { return 2 }
    #|  0
    #|}
  let repository = scope_repository(source)
  let selection = @inventory.Selection::new(
    packages=[],
    files=["src/p/a.mbt"],
    entries=["entry"],
  )
  let selected = scan(
    repository,
    selection,
    profile=Profile::Structural,
    findings=FindingScope::Selected,
    depth=1,
    producer=scan_producer(),
  )
  let reachable = scan(
    repository,
    selection,
    profile=Profile::Structural,
    findings=FindingScope::Reachable,
    depth=1,
    producer=scan_producer(),
  )
  assert_eq(selected.findings().collect().length(), 0)
  assert_true(reachable.findings().collect().length() >= 1)
}

///|
// oracle: A
test "a drawn graph is checked against the requested declaration" {
  let source =
    #|pub type T
    #|pub fn T::output(self : T) -> Int { 1 }
    #|impl Show for T with output(self, logger) { 2 }
  let repository = scope_repository(source)
  let inventory = @inventory.Inventory::build(repository)
  let declarations = inventory
    .declaration_list()
    .filter(d => d.id().display_name() == "T::output")
  assert_eq(declarations.length(), 2)
  let inherent = declarations.filter(d => d.id().kind() is @inventory.Inherent)
  let implementation = declarations.filter(d => {
    d.id().kind() is @inventory.TraitImpl
  })
  assert_eq(inherent.length(), 1)
  assert_eq(implementation.length(), 1)
  let graph = @walk.draw(
    repository.workspace(),
    package_path="m/p",
    entry="T::output",
    depth=0,
  )
  assert_true(graph_belongs_to(graph, inherent[0], "m/p"))
  assert_true(!graph_belongs_to(graph, implementation[0], "m/p"))
}

///|
// oracle: S6
test "coverage reports structural, resolution and semantic dimensions" {
  let result = run_scoped_scan(FindingScope::Reachable)
  let coverage = result.coverage().collect()
  let entries = result.entries().collect()
  // Three records per entry.
  assert_eq(coverage.length(), entries.length() * 3)
  let structural = coverage.filter(c => c.dimension == "structural")
  let resolution = coverage.filter(c => c.dimension == "resolution")
  let semantic = coverage.filter(c => c.dimension == "semantic")
  assert_eq(structural.length(), entries.length())
  assert_eq(resolution.length(), entries.length())
  assert_eq(semantic.length(), entries.length())
  // A structural profile never claims semantic coverage.
  for record in semantic {
    assert_eq(record.status.text(), "not_requested")
  }
  // The accounting counts only the structural dimension, one per entry.
  assert_eq(result.accounting().requested, entries.length())
  assert_eq(result.accounting().violations(), [])
}
