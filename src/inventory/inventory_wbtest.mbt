// The inventory: every file has a disposition, every error is retained, and
// the accounting invariants are derived from typed records.

///|
fn inv_file(path : String, text : String?) -> RepositoryFile {
  RepositoryFile::new(
    path~,
    text~,
    read_error=if text is None { Some("denied") } else { None },
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn inventory_repository() -> Repository {
  let packages = [
    RepositoryPackage::new(
      path="a",
      imports=Map([]),
      config_error=None,
      files=[
        inv_file("src/a/code.mbt", Some("pub fn f() -> Int { 1 }\n")),
        inv_file("src/a/code_test.mbt", Some("test { }\n")),
        inv_file("src/a/missing.mbt", None),
      ],
      unknown_targets=[],
    ),
    RepositoryPackage::new(
      path="b",
      imports=Map([]),
      config_error=Some("no moon.pkg"),
      files=[inv_file("src/b/orphan.mbt", Some("pub fn g() -> Int { 2 }\n"))],
      unknown_targets=[],
    ),
  ]
  Repository::new(module_name="m", source_dir="src", target="native", packages~)
}

///|
// oracle: A
test "dispositions and accounting invariants hold" {
  let inventory = Inventory::build(inventory_repository())
  let accounting = inventory.accounting()
  assert_eq(accounting.violations(), [])
  assert_eq(accounting.discovered, 4)
  assert_eq(accounting.selected, 2)
  assert_eq(accounting.excluded, 2)
  assert_eq(accounting.failed, 1)
  assert_eq(accounting.partial, 1)
  assert_true(inventory.diagnostic_list().iter().any(d => d.kind is Unreadable))
}

///|
// oracle: A
test "a missing package is failed, not omitted" {
  let inventory = Inventory::build(inventory_repository())
  let pkg = inventory.find_package_record("b").unwrap()
  assert_eq(pkg.status, Failed)
  let orphan = pkg.files[0]
  assert_true(!orphan.selected)
  assert_true(orphan.exclusion is Some(PackageConfigMissing))
}

///|
// oracle: A
test "test files are excluded with a typed reason" {
  let inventory = Inventory::build(inventory_repository())
  let test_files = inventory
    .file_list()
    .filter(f => f.path.has_suffix("_test.mbt"))
  assert_eq(test_files.length(), 1)
  assert_true(test_files[0].exclusion is Some(TestFile))
}

///|
// oracle: A
test "declaration identity is independent of display names" {
  let packages = [
    RepositoryPackage::new(
      path="a",
      imports=Map([]),
      config_error=None,
      files=[inv_file("src/a/a.mbt", Some("pub fn f() -> Int { 1 }\n"))],
      unknown_targets=[],
    ),
    RepositoryPackage::new(
      path="b",
      imports=Map([]),
      config_error=None,
      files=[inv_file("src/b/b.mbt", Some("pub fn f() -> Int { 2 }\n"))],
      unknown_targets=[],
    ),
  ]
  let repository = Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages~,
  )
  let inventory = Inventory::build(repository)
  let fs = inventory
    .declaration_list()
    .filter(d => d.id().display_name() == "f")
  assert_eq(fs.length(), 2)
  assert_true(fs[0].id() != fs[1].id())
}

///|
// oracle: A (FIPS 180-2 test vectors)
test "identity digests are SHA-256" {
  assert_eq(
    digest_text(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    digest_text("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
// oracle: S6
test "ambiguous resolution names are flagged, not silently merged" {
  let packages = [
    RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files=[
        inv_file("src/p/a.mbt", Some("pub fn f() -> Int { 1 }\n")),
        inv_file("src/p/b.mbt", Some("pub fn f() -> Int { 2 }\n")),
      ],
      unknown_targets=[],
    ),
  ]
  let inventory = Inventory::build(
    Repository::new(
      module_name="m",
      source_dir="src",
      target="native",
      packages~,
    ),
  )
  // Both declarations are retained, but the shared resolution name is flagged.
  assert_eq(inventory.declaration_list().length(), 2)
  let duplicates = inventory
    .diagnostic_list()
    .filter(d => d.kind is DuplicateDeclaration)
  assert_eq(duplicates.length(), 1)
}

///|
// oracle: S6
test "inherent and trait-impl methods do not share a resolution name" {
  let inherent : ResolutionKey = {
    package_path: "p",
    display_name: "T::f",
    kind: Inherent,
  }
  let trait_impl : ResolutionKey = {
    package_path: "p",
    display_name: "T::f",
    kind: TraitImpl,
  }
  assert_true(inherent != trait_impl)
  let first_free : ResolutionKey = {
    package_path: "p",
    display_name: "f",
    kind: Free,
  }
  let second_free : ResolutionKey = {
    package_path: "p",
    display_name: "f",
    kind: Free,
  }
  assert_true(first_free == second_free)
}
