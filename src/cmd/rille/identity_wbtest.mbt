// The disk path records the inputs it actually read: the module file, every
// package's `moon.pkg` (including a missing one) and every source file, each
// with the digest of the bytes just read.

///|
fn input_paths(repository : @inventory.Repository) -> Array[String] {
  repository.inputs().inputs().map(input => input.relative_path())
}

///|
fn find_input(
  repository : @inventory.Repository,
  path : String,
  kind : @inventory.InputKind,
) -> @inventory.InputRecord? {
  for input in repository.inputs().inputs() {
    if input.relative_path() == path && input.kind() == kind {
      return Some(input)
    }
  }
  None
}

///|
// oracle: A
test "the disk repository records every input it read" {
  let repository = repository_from_disk("testdata/acceptance/repo", "native")
  let manifest = repository.inputs()
  assert_eq(manifest.origin(), "disk")
  assert_eq(manifest.module_name(), "Test/acceptance")
  assert_eq(manifest.source_dir(), "src")
  assert_eq(manifest.target(), "native")
  assert_true(manifest.discovery_complete())
  let paths = input_paths(repository)
  // The module file, a package configuration, a source file and a directory
  // that has sources but no `moon.pkg`.
  assert_true(paths.contains("moon.mod"))
  assert_true(paths.contains("src/semantics/moon.pkg"))
  assert_true(paths.contains("src/semantics/semantics.mbt"))
  assert_true(paths.contains("src/nopkg/moon.pkg"))
  // Every record has the state that was read, and the digest is the digest of
  // the text the inventory holds for the same file.
  let source = find_input(
    repository,
    "src/semantics/semantics.mbt",
    @inventory.InputKind::Source,
  )
  assert_true(source is Some(_))
  if source is Some(record) {
    assert_true(record.state() is @inventory.InputState::Read(_))
    let digest = match record.state() {
      @inventory.InputState::Read(value) => value
      _ => ""
    }
    let inventory = @inventory.Inventory::build(repository)
    let mut found = None
    for file in inventory.file_list() {
      if file.path == "src/semantics/semantics.mbt" {
        found = Some(file)
      }
    }
    assert_true(found is Some(_))
    if found is Some(entry) {
      assert_eq(digest, entry.digest)
    }
  }
  // A source directory without a package configuration is Missing, not absent.
  let config = find_input(
    repository,
    "src/nopkg/moon.pkg",
    @inventory.InputKind::PackageConfig,
  )
  assert_true(config is Some(_))
  if config is Some(record) {
    assert_true(record.state() is @inventory.InputState::Missing)
  }
}

///|
// oracle: A
test "the disk identity is deterministic and target-sensitive" {
  let native = repository_from_disk("testdata/acceptance/repo", "native")
  let again = repository_from_disk("testdata/acceptance/repo", "native")
  let js = repository_from_disk("testdata/acceptance/repo", "js")
  assert_eq(native.inputs().id(), again.inputs().id())
  assert_true(native.inputs().id() != js.inputs().id())
  // The target is in the manifest even when no package changes.
  assert_eq(js.inputs().target(), "js")
}
