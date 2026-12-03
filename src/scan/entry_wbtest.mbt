// Entry identity: an entry is its exact declaration plus the requested depth,
// never a display name. Two declarations that share a name stay two entries,
// and an ambiguous draw is retained as a failed entry with its reason.

///|
fn entry_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn entry_body() -> String {
  "pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {\n" +
  "  if alpha_flag && beta_flag { return 1 }\n" +
  "  if alpha_flag && beta_flag { return 2 }\n" +
  "  0\n" +
  "}\n"
}

///|
fn entry_repository(
  files : Array[@inventory.RepositoryFile],
) -> @inventory.Repository {
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files~,
        unknown_targets=[],
      ),
    ],
  )
}

///|
fn entry_producer() -> @graph.Producer {
  {
    name: "rille",
    version: "0.0.4-test",
    commit: @graph.Known("build-a"),
    module_commit: @graph.Known("module-a"),
  }
}

///|
fn entry_scan(repository : @inventory.Repository) -> ScanResult raise {
  scan(
    repository,
    @inventory.Selection::new(packages=[], files=[], entries=[]),
    profile=Profile::Structural,
    findings=FindingScope::Reachable,
    depth=0,
    producer=entry_producer(),
  )
}

///|
fn entry_declaration() -> @inventory.DeclarationId {
  @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  )
}

///|
// oracle: A
test "one declaration at two depths is two entries" {
  let declaration = entry_declaration()
  let zero = EntryId::new(declaration~, depth=0)
  let one = EntryId::new(declaration~, depth=1)
  assert_true(zero != one)
  assert_eq(zero.declaration(), one.declaration())
  assert_eq(zero.depth(), 0)
  assert_eq(one.depth(), 1)
  // Display text is equal; identity is not.
  assert_eq(zero.text(), one.text())
}

///|
// oracle: A
test "the same node id in two entries is two occurrences" {
  let declaration = entry_declaration()
  let zero = EntryId::new(declaration~, depth=0)
  let one = EntryId::new(declaration~, depth=1)
  let first = OccurrenceId::new(entry=zero, node="n1")
  let second = OccurrenceId::new(entry=one, node="n1")
  assert_true(first != second)
  assert_eq(first.node(), second.node())
}

///|
// oracle: A
test "two declarations with one display name stay two entries" {
  // The same function name in two files of one package: display text cannot
  // tell them apart, the declaration identity can.
  let repository = entry_repository([
    entry_file("src/p/a.mbt", entry_body()),
    entry_file("src/p/b.mbt", entry_body()),
  ])
  let result = entry_scan(repository)
  let entries = result.entries().collect()
  assert_eq(entries.length(), 2)
  let ids : Array[EntryId] = []
  let files : Array[String] = []
  for entry in entries {
    ids.push(entry.id())
    files.push(entry.declaration().id().file())
    // No entry is silently dropped: it either has a graph or says why not.
    match entry.status() {
      @inventory.CoverageStatus::Failed =>
        assert_true(entry.reasons().collect().length() > 0)
      _ => assert_true(entry.graph() is Some(_))
    }
  }
  assert_eq(ids[0].text(), ids[1].text())
  assert_true(ids[0] != ids[1])
  assert_true(files[0] != files[1])
  // A draw that cannot select the requested declaration is a failed entry
  // with its reason, never the other declaration's graph.
  for entry in entries {
    if entry.status() is @inventory.CoverageStatus::Failed {
      let reason = entry.reasons().collect().join(" ")
      // The resolver reports the ambiguity by name; a graph drawn for another
      // declaration is reported as not belonging.
      assert_true(
        reason.contains("does not belong") ||
        reason.contains("ambiguous") ||
        reason.contains("2 definitions of"),
      )
    }
  }
}

///|
// oracle: A
test "a finding keeps the declaration that owns each site" {
  let repository = entry_repository([entry_file("src/p/a.mbt", entry_body())])
  let result = entry_scan(repository)
  let findings = result.findings().collect()
  assert_eq(findings.length(), 1)
  let finding = findings[0]
  // Two anchored sites (the two `if` conditions), each naming the exact
  // declaration rather than a display name.
  let anchors = finding.sites().collect()
  assert_eq(anchors.length(), 2)
  let first = anchors[0]
  assert_true(first.declaration() is Some(_))
  if first.declaration() is Some(declaration) {
    assert_eq(declaration.file(), "src/p/a.mbt")
    assert_eq(declaration.display_name(), "f")
  }
  // Every anchor and every occurrence carries that same exact owner.
  for anchor in anchors {
    assert_eq(anchor.declaration(), first.declaration())
  }
  for occurrence in finding.occurrences() {
    assert_eq(occurrence.declaration(), first.declaration())
  }
}
