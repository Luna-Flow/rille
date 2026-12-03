// Selectors: package/file scopes compose, entries refine them, and an
// ambiguous selector is an error with candidates.

///|
fn sel_file(path : String, text : String) -> RepositoryFile {
  RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn selection_repository() -> Repository {
  let packages = [
    RepositoryPackage::new(
      path="a",
      imports=Map([]),
      config_error=None,
      files=[
        sel_file(
          "src/a/a.mbt", "pub fn f() -> Int { 1 }\npub fn g() -> Int { 2 }\n",
        ),
        sel_file("src/a/a_test.mbt", "test { }\n"),
      ],
      unknown_targets=[],
    ),
    RepositoryPackage::new(
      path="b",
      imports=Map([]),
      config_error=None,
      files=[sel_file("src/b/b.mbt", "pub fn f() -> Int { 3 }\n")],
      unknown_targets=[],
    ),
  ]
  Repository::new(module_name="m", source_dir="src", target="native", packages~)
}

///|
// oracle: A
test "no selector means every eligible entry" {
  let inventory = Inventory::build(selection_repository())
  let scope = inventory.select(Selection::none())
  assert_eq(scope.entries().collect().length(), 3)
  assert_eq(scope.files().collect(), ["src/a/a.mbt", "src/b/b.mbt"])
}

///|
// oracle: A
test "package and file selectors compose by union" {
  let inventory = Inventory::build(selection_repository())
  let selection = Selection::new(packages=["a"], files=["src/b/b.mbt"], entries=[])
  let scope = inventory.select(selection)
  assert_eq(scope.files().collect(), ["src/a/a.mbt", "src/b/b.mbt"])
  assert_eq(scope.entries().collect().length(), 3)
}

///|
// oracle: A
test "an entry selector refines the selected scope" {
  let inventory = Inventory::build(selection_repository())
  let scope = inventory.select(
    Selection::new(packages=["a"], files=[], entries=["f"]),
  )
  let entries = scope.entries().collect()
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].id().package_path(), "a")
}

///|
// oracle: A
test "an ambiguous entry is an error with candidates" {
  let inventory = Inventory::build(selection_repository())
  let ambiguous = try
    inventory.select(Selection::new(packages=[], files=[], entries=["f"]))
  catch {
    AmbiguousEntry(entry~, candidates~) => {
      assert_eq(entry, "f")
      assert_eq(candidates.length(), 2)
      true
    }
    _ => false
  } noraise {
    _ => false
  }
  assert_true(ambiguous)
}

///|
// oracle: A
test "unknown and excluded files are explicit" {
  let inventory = Inventory::build(selection_repository())
  let excluded = try
    inventory.select(
      Selection::new(files=["src/a/a_test.mbt"], packages=[], entries=[]),
    )
  catch {
    ExcludedFile(path~, ..) => path == "src/a/a_test.mbt"
    _ => false
  } noraise {
    _ => false
  }
  assert_true(excluded)
  let escape = try
    inventory.select(
      Selection::new(files=["../outside.mbt"], packages=[], entries=[]),
    )
  catch {
    InvalidPath(..) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(escape)
}

///|
// oracle: A
test "an unknown entry names its candidates" {
  let inventory = Inventory::build(selection_repository())
  let unknown = try
    inventory.select(
      Selection::new(files=["src/a/a.mbt"], packages=[], entries=["missing"]),
    )
  catch {
    UnknownEntry(entry~, candidates~) => {
      assert_eq(entry, "missing")
      assert_eq(candidates.length(), 0)
      true
    }
    _ => false
  } noraise {
    _ => false
  }
  assert_true(unknown)
}
