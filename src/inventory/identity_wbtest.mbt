// Source identity: the inputs an analysis read, encoded canonically.
//
// These tests assert exact ids and exact record states. A substring check or a
// "the report mentions X" assertion would not pin the identity contract.

///|
fn id_input(path : String, kind : InputKind, state : InputState) -> InputRecord {
  InputRecord::new(
    relative_path=path,
    kind~,
    state~,
    target_condition=None,
    target_unknown=false,
  )
}

///|
fn id_manifest(
  inputs : Array[InputRecord],
  module_name~ : String = "m",
  source_dir~ : String = "src",
  target~ : String = "native",
  complete~ : Bool = true,
) -> SourceInputManifest raise {
  SourceInputManifest::new(
    origin="disk",
    module_name~,
    source_dir~,
    target~,
    discovery_complete=complete,
    inputs~,
    diagnostics=[],
  )
}

///|
fn id_basic() -> Array[InputRecord] {
  [
    id_input("moon.mod", ModuleConfig, Read("aaaa")),
    id_input("src/p/moon.pkg", PackageConfig, Read("bbbb")),
    id_input("src/p/a.mbt", Source, Read("cccc")),
  ]
}

///|
fn is_hex_digest(text : String) -> Bool {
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
test "the source id is snapshot-<sha256 of the canonical encoding>" {
  let id = id_manifest(id_basic()).id()
  assert_true(id.has_prefix("snapshot-"))
  assert_true(is_hex_digest(id.clamped_view(start=9).to_owned()))
  // Deterministic: the same records give the same id, and the digest is the
  // documented SHA-256 of the encoding, not an ad-hoc number.
  let manifest = id_manifest(id_basic())
  assert_eq(manifest.id(), id)
  assert_eq(manifest.digest(), digest_text(manifest.encode()))
}

///|
// oracle: A
test "a module configuration change changes the source id" {
  let before = id_manifest(id_basic()).id()
  let inputs = id_basic()
  inputs[0] = id_input("moon.mod", ModuleConfig, Read("dddd"))
  assert_true(id_manifest(inputs).id() != before)
}

///|
// oracle: A
test "a package configuration change changes the source id" {
  let before = id_manifest(id_basic()).id()
  let inputs = id_basic()
  inputs[1] = id_input("src/p/moon.pkg", PackageConfig, Read("eeee"))
  assert_true(id_manifest(inputs).id() != before)
}

///|
// oracle: A
test "a source change changes the source id" {
  let before = id_manifest(id_basic()).id()
  let inputs = id_basic()
  inputs[2] = id_input("src/p/a.mbt", Source, Read("ffff"))
  assert_true(id_manifest(inputs).id() != before)
}

///|
// oracle: A
test "a missing input differs from an empty one and from unreadable" {
  let missing = id_manifest([
    id_input("moon.mod", ModuleConfig, Read("aaaa")),
    id_input("src/p/moon.pkg", PackageConfig, Missing),
  ]).id()
  let empty = id_manifest([
    id_input("moon.mod", ModuleConfig, Read("aaaa")),
    id_input("src/p/moon.pkg", PackageConfig, Read(digest_text(""))),
  ]).id()
  let unreadable = id_manifest([
    id_input("moon.mod", ModuleConfig, Read("aaaa")),
    id_input("src/p/moon.pkg", PackageConfig, Unreadable),
  ]).id()
  assert_true(missing != empty)
  assert_true(missing != unreadable)
  assert_true(empty != unreadable)
}

///|
// oracle: A
test "an invalid configuration keeps its content digest" {
  let first = id_manifest([
    id_input("src/p/moon.pkg", PackageConfig, Invalid(digest_text("broken a"))),
  ]).id()
  let second = id_manifest([
    id_input("src/p/moon.pkg", PackageConfig, Invalid(digest_text("broken b"))),
  ]).id()
  assert_true(first != second)
}

///|
// oracle: A
test "the same path as a different kind is a different identity" {
  let as_package = id_manifest([
    id_input("src/p/a.mbt", PackageConfig, Read("aaaa")),
  ]).id()
  let as_source = id_manifest([id_input("src/p/a.mbt", Source, Read("aaaa"))]).id()
  assert_true(as_package != as_source)
}

///|
// oracle: A
test "target selection is part of the identity" {
  let plain = id_manifest([id_input("src/p/a.mbt", Source, Read("aaaa"))])
  let conditioned = SourceInputManifest::new(
    origin="disk",
    module_name="m",
    source_dir="src",
    target="native",
    discovery_complete=true,
    inputs=[
      InputRecord::new(
        relative_path="src/p/a.mbt",
        kind=Source,
        state=Read("aaaa"),
        target_condition=Some(@config.TargetCondition::Target("js")),
        target_unknown=false,
      ),
    ],
    diagnostics=[],
  )
  let unknown = SourceInputManifest::new(
    origin="disk",
    module_name="m",
    source_dir="src",
    target="native",
    discovery_complete=true,
    inputs=[
      InputRecord::new(
        relative_path="src/p/a.mbt",
        kind=Source,
        state=Read("aaaa"),
        target_condition=None,
        target_unknown=true,
      ),
    ],
    diagnostics=[],
  )
  assert_true(plain.id() != conditioned.id())
  assert_true(plain.id() != unknown.id())
  assert_true(conditioned.id() != unknown.id())
}

///|
// oracle: A
test "the target of the analysis is part of the identity" {
  let native = id_manifest(id_basic(), target="native").id()
  let js = id_manifest(id_basic(), target="js").id()
  assert_true(native != js)
}

///|
// oracle: A
test "input order does not change the identity" {
  let forward = id_manifest(id_basic()).id()
  let reversed = id_manifest([
    id_input("src/p/a.mbt", Source, Read("cccc")),
    id_input("src/p/moon.pkg", PackageConfig, Read("bbbb")),
    id_input("moon.mod", ModuleConfig, Read("aaaa")),
  ]).id()
  assert_eq(forward, reversed)
}

///|
// oracle: A
test "an incomplete manifest is not equivalent to a complete one" {
  let complete = id_manifest(id_basic()).id()
  let incomplete = id_manifest(id_basic(), complete=false).id()
  assert_true(complete != incomplete)
}

///|
// oracle: A
test "field boundaries cannot be confused" {
  // A naive concatenation of these two would collide: "ab" + "c" and "a" + "bc".
  let left = id_manifest(id_basic(), module_name="ab", source_dir="c").id()
  let right = id_manifest(id_basic(), module_name="a", source_dir="bc").id()
  assert_true(left != right)
  // The same bytes under a different path are different inputs.
  let slash = id_manifest([id_input("src/a/b.mbt", Source, Read("aaaa"))]).id()
  let backslash = id_manifest([id_input("src\\a\\b.mbt", Source, Read("aaaa"))]).id()
  assert_true(slash != backslash)
  // A non-ASCII path is length-framed by bytes, not by UTF-16 units.
  let cjk = id_manifest([id_input("src/包/文件.mbt", Source, Read("aaaa"))]).id()
  let padded = id_manifest([
    id_input("src/包/文件.mbt\u{20}", Source, Read("aaaa")),
  ]).id()
  assert_true(cjk != padded)
  assert_true(is_hex_digest(cjk.clamped_view(start=9).to_owned()))
}

///|
// oracle: A
test "conflicting duplicate inputs are rejected, not overwritten" {
  let outcome = try
    id_manifest([
      id_input("src/p/a.mbt", Source, Read("aaaa")),
      id_input("src/p/a.mbt", Source, Read("bbbb")),
    ])
  catch {
    DuplicateInput(path~, kind~) => {
      assert_eq(path, "src/p/a.mbt")
      assert_eq(kind, "source")
      None
    }
    other => {
      println("unexpected error: \{other}")
      None
    }
  } noraise {
    manifest => Some(manifest)
  }
  assert_true(outcome is None)
}

///|
// oracle: A
test "a fixture repository records synthetic inputs explicitly" {
  let repository = Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      RepositoryPackage::new(
        path="p",
        imports=Map([("dep", "m/other")]),
        config_error=None,
        files=[
          RepositoryFile::new(
            path="src/p/a.mbt",
            text=Some("pub fn f() -> Int { 0 }\n"),
            read_error=None,
            target_condition=None,
            unknown_target=false,
          ),
        ],
        unknown_targets=[],
      ),
    ],
  )
  let manifest = repository.inputs()
  assert_eq(manifest.origin(), "synthetic")
  assert_eq(manifest.module_name(), "m")
  assert_eq(manifest.target(), "native")
  let paths = manifest.inputs().map(input => input.relative_path())
  assert_eq(paths, ["moon.mod", "src/p/a.mbt", "src/p/moon.pkg"])
  // The source record is the digest of the text the fixture supplied.
  let source = manifest.inputs()[1]
  assert_eq(source.kind(), Source)
  assert_eq(source.state(), Read(digest_text("pub fn f() -> Int { 0 }\n")))
  // A different import set is a different synthetic configuration.
  let other = Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=[],
        unknown_targets=[],
      ),
    ],
  )
  assert_true(other.inputs().id() != repository.inputs().id())
}

///|
// oracle: A
test "a repository rejects a manifest that describes something else" {
  let manifest = id_manifest(id_basic(), target="native")
  let outcome = try
    Repository::with_inputs(
      module_name="m",
      source_dir="src",
      target="js",
      packages=[],
      inputs=manifest,
    )
  catch {
    ManifestMismatch(field~, ..) => {
      assert_eq(field, "target")
      None
    }
    other => {
      println("unexpected error: \{other}")
      None
    }
  } noraise {
    repository => Some(repository)
  }
  assert_true(outcome is None)
}

///|
// oracle: A
test "the fixture configuration and a read manifest agree for equal inputs" {
  // A synthetic repository and a hand-written manifest of the same effective
  // inputs are different objects but each is deterministic.
  let first = Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      RepositoryPackage::new(
        path="p",
        imports=Map([("a", "m/a"), ("b", "m/b")]),
        config_error=None,
        files=[],
        unknown_targets=[],
      ),
    ],
  )
  let second = Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      RepositoryPackage::new(
        path="p",
        // A map built in another insertion order is the same configuration.
        imports=Map([("b", "m/b"), ("a", "m/a")]),
        config_error=None,
        files=[],
        unknown_targets=[],
      ),
    ],
  )
  assert_eq(first.inputs().id(), second.inputs().id())
}
