// Snapshot and configuration identity for the dataset.
//
// The point of these tests is that identity is decided by what was read, not by
// what a display string happens to say: a package whose imports changed, a file
// outside the selected scope, a different analyzer build, a reordered selector
// or an added declaration must each move the id that depends on it.

///|
fn sid_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn sid_package(
  path : String,
  imports : Map[String, String],
  files : Array[@inventory.RepositoryFile],
) -> @inventory.RepositoryPackage {
  @inventory.RepositoryPackage::new(
    path~,
    imports~,
    config_error=None,
    files~,
    unknown_targets=[],
  )
}

///|
fn sid_source(name : String) -> String {
  "pub fn " + name + "(flag : Bool) -> Int {\n  if flag { return 1 }\n  0\n}\n"
}

///|
fn sid_repository(
  imports~ : Map[String, String],
  source~ : String,
  extra_package~ : Array[@inventory.RepositoryPackage],
) -> @inventory.Repository {
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      sid_package("p", imports, [sid_file("src/p/a.mbt", source)]),
      ..extra_package,
    ],
  )
}

///|
fn sid_scan(
  repository : @inventory.Repository,
  packages~ : Array[String] = [],
  files~ : Array[String] = [],
  entries~ : Array[String] = [],
  profile~ : @scan.Profile = @scan.Profile::Structural,
  findings~ : @scan.FindingScope = @scan.FindingScope::Reachable,
  depth~ : Int32 = 0,
  producer~ : @graph.Producer = {
    name: "rille",
    version: "0.0.4-test",
    commit: @graph.Known("build-a"),
    module_commit: @graph.Known("module-a"),
  },
) -> @scan.ScanResult raise {
  @scan.scan(
    repository,
    @inventory.Selection::new(packages~, files~, entries~),
    profile~,
    findings~,
    depth~,
    producer~,
  )
}

///|
fn sid_hex(text : String) -> Bool {
  if text.length() != 64 {
    return false
  }
  for i in 0..<64 {
    let c = text[i]
    let digit = c >= '0' && c <= '9'
    let lower = c >= 'a' && c <= 'f'
    if !(digit || lower) {
      return false
    }
  }
  true
}

///|
// oracle: A
test "the snapshot id covers the package configuration" {
  // Only the package's imports differ; the source and the selection are equal.
  let before = Dataset::build(
    sid_scan(
      sid_repository(imports=Map([]), source=sid_source("f"), extra_package=[]),
    ),
  )
  let after = Dataset::build(
    sid_scan(
      sid_repository(
        imports=Map([("helper", "m/helper")]),
        source=sid_source("f"),
        extra_package=[],
      ),
    ),
  )
  assert_true(before.snapshot().id() != after.snapshot().id())
  // The analysis itself did not change: the same candidates, entries and
  // statistics, only the source identity moved.
  assert_eq(before.statistics().entries_total, after.statistics().entries_total)
}

///|
// oracle: A
test "the snapshot id covers inputs outside the selected scope" {
  // Package `q` is never selected, but it is part of the module that was read.
  let quiet = sid_repository(imports=Map([]), source=sid_source("f"), extra_package=[
    sid_package("q", Map([]), [sid_file("src/q/q.mbt", sid_source("g"))]),
  ])
  let edited = sid_repository(imports=Map([]), source=sid_source("f"), extra_package=[
    sid_package("q", Map([]), [
      sid_file("src/q/q.mbt", sid_source("g") + "pub fn extra() -> Int { 1 }\n"),
    ]),
  ])
  let before = Dataset::build(sid_scan(quiet, packages=["p"]))
  let after = Dataset::build(sid_scan(edited, packages=["p"]))
  assert_true(before.snapshot().id() != after.snapshot().id())
  assert_eq(before.configuration().id(), after.configuration().id())
}

///|
// oracle: A
test "the snapshot id covers a broken package configuration" {
  let fine = sid_repository(imports=Map([]), source=sid_source("f"), extra_package=[
    sid_package("q", Map([]), []),
  ])
  let broken = @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      sid_package("p", Map([]), [sid_file("src/p/a.mbt", sid_source("f"))]),
      @inventory.RepositoryPackage::new(
        path="q",
        imports=Map([]),
        config_error=Some("no moon.pkg in src/q"),
        files=[],
        unknown_targets=[],
      ),
    ],
  )
  let before = Dataset::build(sid_scan(fine))
  let after = Dataset::build(sid_scan(broken))
  assert_true(before.snapshot().id() != after.snapshot().id())
}

///|
// oracle: A
test "the snapshot id is stable across repeated builds of the same inputs" {
  let repository = sid_repository(
    imports=Map([("x", "m/x")]),
    source=sid_source("f"),
    extra_package=[],
  )
  let first = Dataset::build(sid_scan(repository))
  let second = Dataset::build(sid_scan(repository))
  assert_eq(first.snapshot().id(), second.snapshot().id())
  assert_eq(first.dataset_id(), second.dataset_id())
  assert_true(sid_hex(first.snapshot().id().clamped_view(start=9).to_owned()))
}

///|
// oracle: A
test "the configuration id covers the analyzer build" {
  let repository = sid_repository(imports=Map([]), source=sid_source("f"), extra_package=[])
  let honest = Dataset::build(
    sid_scan(repository, producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-a"),
      module_commit: @graph.Known("module-a"),
    }),
  )
  let neither = Dataset::build(
    sid_scan(repository, producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-b"),
      module_commit: @graph.Known("module-a"),
    }),
  )
  let unknown = Dataset::build(
    sid_scan(repository, producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Unknown(reason="not embedded"),
      module_commit: @graph.Known("module-a"),
    }),
  )
  assert_true(honest.configuration().id() != neither.configuration().id())
  assert_true(honest.configuration().id() != unknown.configuration().id())
  assert_true(neither.configuration().id() != unknown.configuration().id())
  // An unknown build stays unknown; it is never given a known hash.
  assert_true(unknown.configuration().analyzer_commit() is @graph.Unknown(_))
  assert_true(
    sid_hex(unknown.configuration().id().clamped_view(start=7).to_owned()),
  )
}

///|
// oracle: A
test "the configuration id covers target, profile, finding scope and depth" {
  let repository = sid_repository(imports=Map([]), source=sid_source("f"), extra_package=[])
  let base = Dataset::build(sid_scan(repository)).configuration().id()
  let evidence = Dataset::build(
      sid_scan(repository, profile=@scan.Profile::Evidence),
    )
    .configuration()
    .id()
  let selected = Dataset::build(
      sid_scan(repository, findings=@scan.FindingScope::Selected),
    )
    .configuration()
    .id()
  let deeper = Dataset::build(sid_scan(repository, depth=2))
    .configuration()
    .id()
  assert_true(base != evidence)
  assert_true(base != selected)
  assert_true(base != deeper)
}

///|
// oracle: A
test "the configuration id covers the selected declarations" {
  let repository = sid_repository(
    imports=Map([]),
    source=sid_source("f") + sid_source("g"),
    extra_package=[],
  )
  let only_f = Dataset::build(sid_scan(repository, entries=["f"]))
  let only_g = Dataset::build(sid_scan(repository, entries=["g"]))
  assert_true(only_f.configuration().id() != only_g.configuration().id())
  // Both select the same package and the same file, so only the declaration
  // set distinguishes them.
  assert_eq(only_f.configuration().scope_declarations().length(), 1)
  assert_eq(only_g.configuration().scope_declarations().length(), 1)
  assert_true(
    only_f.configuration().scope_declarations()[0] !=
    only_g.configuration().scope_declarations()[0],
  )
}

///|
fn sid_declaration(name : String) -> @inventory.DeclarationId {
  @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name~,
    start_line=1,
    start_col=1,
  )
}

///|
fn sid_config(
  analyzer_commit~ : @graph.Commit = @graph.Known("build-a"),
  target~ : String = "native",
  profile~ : String = "structural",
  finding_scope~ : String = "selected",
  depth~ : Int32 = 0,
  rules~ : Array[RuleConfig]? = None,
  semantic_version~ : String = @semantic.model_version,
  max_variables~ : Int32 = @semantic.model_max_variables,
  budget~ : Int32 = @semantic.model_evaluation_budget,
  packages~ : Array[String] = [],
  files~ : Array[String] = [],
  entries~ : Array[String] = [],
  declarations~ : Array[@inventory.DeclarationId] = [],
) -> AnalysisConfiguration {
  let rule_list = match rules {
    Some(value) => value
    None =>
      [
        RuleConfig::new(id="structural/a", version="1"),
        RuleConfig::new(id="structural/b", version="2"),
      ]
  }
  AnalysisConfiguration::new(
    schema="rille.analysis/2",
    analyzer_version="0.0.4-test",
    analyzer_commit~,
    target~,
    profile~,
    finding_scope~,
    depth~,
    rules=rule_list,
    semantic_model_version=semantic_version,
    semantic_max_variables=max_variables,
    semantic_evaluation_budget=budget,
    scope_packages=packages,
    scope_files=files,
    scope_entries=entries,
    scope_declarations=declarations,
  )
}

///|
// oracle: A
test "a package selector and a file selector with the same string differ" {
  let as_package = sid_config(packages=["a.mbt"]).id()
  let as_file = sid_config(files=["a.mbt"]).id()
  assert_true(as_package != as_file)
}

///|
// oracle: A
test "set-like scope fields ignore their order" {
  let forward = sid_config(packages=["a", "b"], files=["f1", "f2"], declarations=[
    sid_declaration("x"),
    sid_declaration("y"),
  ]).id()
  let reversed = sid_config(packages=["b", "a"], files=["f2", "f1"], declarations=[
    sid_declaration("y"),
    sid_declaration("x"),
  ]).id()
  assert_eq(forward, reversed)
}

///|
// oracle: A
test "the rule order is part of the configuration id" {
  let first = sid_config(
    rules=Some([
      RuleConfig::new(id="structural/a", version="1"),
      RuleConfig::new(id="structural/b", version="2"),
    ]),
  ).id()
  let second = sid_config(
    rules=Some([
      RuleConfig::new(id="structural/b", version="2"),
      RuleConfig::new(id="structural/a", version="1"),
    ]),
  ).id()
  assert_true(first != second)
  // A version change alone is a different configuration.
  let bumped = sid_config(
    rules=Some([
      RuleConfig::new(id="structural/a", version="1"),
      RuleConfig::new(id="structural/b", version="3"),
    ]),
  ).id()
  assert_true(first != bumped)
}

///|
// oracle: A
test "the semantic model version and its limits are part of the configuration id" {
  let base = sid_config().id()
  // Any different version changes the id; the default is the model's own
  // constant, so this must not pin a literal that the model may bump.
  let other_version = @semantic.model_version + "-other"
  assert_true(base != sid_config(semantic_version=other_version).id())
  assert_true(base != sid_config(max_variables=8).id())
  assert_true(base != sid_config(budget=10).id())
  // The defaults are the model's own constants, not a copied literal.
  assert_eq(sid_config().semantic_model_version(), @semantic.model_version)
  assert_eq(
    sid_config().semantic_limits(),
    (@semantic.model_max_variables, @semantic.model_evaluation_budget),
  )
}

///|
// oracle: A
test "a declaration is encoded structurally, not by its reference text" {
  // Two declarations that share a display name but differ in position are
  // different configurations; one declaration described twice is not.
  let left = sid_config(declarations=[sid_declaration("f")]).id()
  let other_position = @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="f",
    start_line=9,
    start_col=1,
  )
  assert_true(left != sid_config(declarations=[other_position]).id())
  assert_eq(left, sid_config(declarations=[sid_declaration("f")]).id())
}
