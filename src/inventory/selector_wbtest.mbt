// The framed declaration selector: exact, snapshot- and target-bound, and
// decodable for paths that the display text cannot tell apart.

///|
fn sw_decl(package_path : String, file : String) -> DeclarationId {
  DeclarationId::new(
    package_path~,
    file~,
    kind=Free,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  )
}

///|
// oracle: A
test "a selector round-trips paths with spaces, colons and non-ASCII text" {
  for
    id in [
      sw_decl("", "src/a b:c.mbt"),
      sw_decl("p:q", "r.mbt"),
      sw_decl("ü", "src/ü/ä 1:2 x kind=fn.mbt"),
      DeclarationId::new(
        package_path="p",
        file="p/t.mbt",
        kind=Inherent,
        owner="T",
        name="m",
        start_line=12,
        start_col=0,
      ),
    ] {
    let text = id.selector(source_snapshot="snapshot-1", target="native")
    assert_true(is_declaration_selector(text))
    match parse_declaration_selector(text) {
      Ok(selector) => {
        assert_eq(selector.declaration(), id)
        assert_eq(selector.source_snapshot(), "snapshot-1")
        assert_eq(selector.target(), "native")
      }
      Err(reason) => fail(reason)
    }
  }
}

///|
// oracle: A
test "a malformed or non-canonical selector is refused" {
  let good = sw_decl("p", "p/a.mbt").selector(
    source_snapshot="s",
    target="native",
  )
  let refused = (text : String) => parse_declaration_selector(text) is Err(_)
  assert_true(refused("p:p/a.mbt:1:1 f kind=fn"))
  assert_true(refused(good + "x"))
  assert_true(refused(good + "0:"))
  assert_true(refused(good.replace(old=":1:s", new=":01:s")))
  assert_true(refused(declaration_selector_prefix + "1:s"))
  // Field-level checks: kind, line, owner.
  let build = (fields : Array[String]) => {
    let body = StringBuilder()
    for f in fields {
      body.write_string(identity_atom(f))
    }
    declaration_selector_prefix + body.to_string()
  }
  let fields = ["s", "native", "p", "p/a.mbt", "fn", "", "f", "1", "1"]
  assert_true(parse_declaration_selector(build(fields)) is Ok(_))
  let with_field = (i : Int32, value : String) => {
    let copy = fields.copy()
    copy[i] = value
    build(copy)
  }
  assert_true(refused(with_field(4, "function")))
  assert_true(refused(with_field(7, "0")))
  assert_true(refused(with_field(7, "01")))
  assert_true(refused(with_field(5, "T")))
  assert_true(refused(with_field(0, "")))
  assert_true(refused(with_field(1, "")))
}

///|
/// Two packages whose display texts collide: `p` holding `q:r.mbt` and `p:q`
/// holding `r.mbt` both print `p:q:r.mbt:1:1 f kind=fn`.
fn colliding_inventory() -> Inventory {
  let file = (path : String) => {
    RepositoryFile::new(
      path~,
      text=Some("pub fn f() -> Int { 1 }\n"),
      read_error=None,
      target_condition=None,
      unknown_target=false,
    )
  }
  Inventory::build(
    Repository::new(module_name="m", source_dir="", target="native", packages=[
      RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=[file("q:r.mbt")],
        unknown_targets=[],
      ),
      RepositoryPackage::new(
        path="p:q",
        imports=Map([]),
        config_error=None,
        files=[file("r.mbt")],
        unknown_targets=[],
      ),
    ]),
  )
}

///|
// oracle: A
test "an ambiguous display text is refused; the framed selector is exact" {
  let inventory = colliding_inventory()
  let first = sw_decl("p", "q:r.mbt")
  let second = sw_decl("p:q", "r.mbt")
  assert_eq(first.canonical(), second.canonical())
  let ambiguous = try {
    ignore(
      inventory.select(
        Selection::new(packages=[], files=[], entries=[], declaration_texts=[
          first.canonical(),
        ]),
      ),
    )
    ""
  } catch {
    AmbiguousEntry(candidates~, ..) => candidates.join("\n")
    e => "\{e}"
  }
  assert_true(ambiguous.contains("`q:r.mbt`"))
  assert_true(ambiguous.contains("`r.mbt`"))
  assert_true(ambiguous.contains("selector"))
  // Each exact identity selects exactly its own declaration.
  for id in [first, second] {
    let text = id.selector(source_snapshot="s", target="native")
    let decoded = match parse_declaration_selector(text) {
      Ok(selector) => selector.declaration()
      Err(reason) => fail(reason)
    }
    let scope = inventory.select(
      Selection::new(packages=[], files=[], entries=[], declarations=[decoded]),
    )
    let entries = scope.entries().collect()
    assert_eq(entries.length(), 1)
    assert_eq(entries[0].id(), id)
  }
}
