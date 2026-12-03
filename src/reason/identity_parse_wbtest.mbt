// Decoding the canonical model identity: every accepted text is exactly the
// encoding of the identity it decodes to, and nothing else is accepted.

///|
fn parse_program_identity(
  bindings : Array[BindingDescriptor],
  declaration~ : String = "14:declaration/v21:71:a1:b2:fn0:1:f1:11:1",
  snapshot~ : String = "snapshot-1",
  assumptions~ : Array[String] = ["the parameters are immutable Bool values"],
) -> ModelIdentity raise ReasonError {
  Model::program(
    source_snapshot_id=snapshot,
    target="native",
    declaration~,
    kind="immutable_bool_parameters",
    semantic_version="semantic-local/4",
    assumptions~,
    binding_domain=bindings,
    max_variables=12,
    evaluation_budget=1000000,
  ).identity()
}

///|
fn parse_abstract_identity() -> ModelIdentity raise ReasonError {
  Model::synthetic(
    namespace_name="test",
    kind="test",
    assumptions=["a and b are independent"],
    binding_domain=[
      BindingDescriptor::new(name="a", function_ordinal=0, binder_ordinal=0),
      BindingDescriptor::new(name="b", function_ordinal=0, binder_ordinal=1),
    ],
    max_variables=4,
    evaluation_budget=64,
  ).identity()
}

///|
/// Replaces the first occurrence of `old` in `text` by `new`.
fn parse_replace(text : String, old : String, new : String) -> String {
  match text.find(old) {
    Some(i) =>
      text.clamped_view(end=i).to_owned() +
      new +
      text.clamped_view(start=i + old.length()).to_owned()
    None => abort("no `\{old}` in \{text}")
  }
}

///|
test "program and abstract identities round-trip exactly" {
  let program = parse_program_identity([
    BindingDescriptor::new(name="a#0", function_ordinal=3, binder_ordinal=0),
    BindingDescriptor::new(name="b#1", function_ordinal=3, binder_ordinal=1),
  ])
  assert_eq(ModelIdentity::parse(program.text()), Some(program))
  let abstract_ = parse_abstract_identity()
  assert_eq(ModelIdentity::parse(abstract_.text()), Some(abstract_))
}

///|
test "unicode fields, nested bindings and the empty domain round-trip" {
  let unicode = parse_program_identity(
    [
      BindingDescriptor::new(name="真#0", function_ordinal=0, binder_ordinal=0),
      BindingDescriptor::new(
        name="ü:1#1",
        function_ordinal=0,
        binder_ordinal=1,
      ),
    ],
    snapshot="snapshot-ü",
    assumptions=["値は不変", ""],
  )
  assert_eq(ModelIdentity::parse(unicode.text()), Some(unicode))
  let empty = parse_program_identity([], assumptions=[])
  assert_eq(ModelIdentity::parse(empty.text()), Some(empty))
  assert_eq(empty.binding_domain().length(), 0)
}

///|
test "every proper prefix and every extension is refused" {
  let identity = parse_program_identity([
    BindingDescriptor::new(name="真#0", function_ordinal=0, binder_ordinal=0),
  ])
  let text = identity.text()
  // Every frame boundary is a prefix, so this covers truncation at each one.
  for i in 0..<text.length() {
    assert_eq(ModelIdentity::parse(text.clamped_view(end=i).to_owned()), None)
  }
  assert_eq(ModelIdentity::parse(text + "x"), None)
  assert_eq(ModelIdentity::parse(text + "0:"), None)
  assert_eq(ModelIdentity::parse(text + text), None)
  let abstract_ = parse_abstract_identity().text()
  for i in 0..<abstract_.length() {
    assert_eq(
      ModelIdentity::parse(abstract_.clamped_view(end=i).to_owned()),
      None,
    )
  }
}

///|
test "wrong field counts, unknown variants and wrong tags are refused" {
  let text = parse_program_identity([]).text()
  // The outer count says nine or eleven fields.
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, "17:model-identity/v12:10", "17:model-identity/v11:9"),
    ),
    None,
  )
  assert_eq(
    ModelIdentity::parse(
      parse_replace(
        text, "17:model-identity/v12:10", "17:model-identity/v12:11",
      ),
    ),
    None,
  )
  // A program with an abstract's field count.
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, "17:model-identity/v12:10", "17:model-identity/v11:7"),
    ),
    None,
  )
  assert_eq(
    ModelIdentity::parse(parse_replace(text, "7:program", "7:progrom")),
    None,
  )
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, "17:model-identity/v1", "17:model-identity/v2"),
    ),
    None,
  )
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, "11:assumptions", "11:assumptionz"),
    ),
    None,
  )
  // The assumption list claims two elements and has one.
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, "11:assumptions1:1", "11:assumptions1:2"),
    ),
    None,
  )
}

///|
test "numbers must be canonical and in range" {
  let text = parse_program_identity([
    BindingDescriptor::new(name="a#0", function_ordinal=0, binder_ordinal=0),
  ]).text()
  // max_variables `12` and budget `1000000`.
  for bad in ["13", "0", "-1", "012", "+12", " 12", "99999999999"] {
    let n = @utf8.encode(bad).length().to_string()
    assert_eq(
      ModelIdentity::parse(parse_replace(text, "2:12", n + ":" + bad)),
      None,
    )
  }
  for bad in ["0", "-5", "01000000", "2147483648", "1e6"] {
    let n = @utf8.encode(bad).length().to_string()
    assert_eq(
      ModelIdentity::parse(parse_replace(text, "7:1000000", n + ":" + bad)),
      None,
    )
  }
  // A frame length with a leading zero or too many digits.
  assert_eq(ModelIdentity::parse(parse_replace(text, "2:12", "02:12")), None)
  assert_eq(
    ModelIdentity::parse(parse_replace(text, "2:12", "99999999999:12")),
    None,
  )
  assert_eq(ModelIdentity::parse(parse_replace(text, "2:12", "-2:12")), None)
}

///|
test "a frame length that splits a UTF-8 character is refused" {
  let text = parse_program_identity(
    [BindingDescriptor::new(name="a#0", function_ordinal=0, binder_ordinal=0)],
    snapshot="sü",
  ).text()
  // `sü` is three bytes; claiming two cuts `ü` in half and shifts the frames.
  assert_eq(ModelIdentity::parse(parse_replace(text, "3:sü", "2:sü")), None)
  assert_eq(ModelIdentity::parse(parse_replace(text, "3:sü", "4:sü")), None)
}

///|
test "duplicate or invalid binding descriptors are refused" {
  let one = BindingDescriptor::new(
    name="a#0",
    function_ordinal=0,
    binder_ordinal=0,
  )
  let text = parse_program_identity([one]).text()
  let binding = "10:binding/v11:33:a#01:01:0"
  // Two copies of one binding: a duplicate name and a duplicate ordinal pair.
  let duplicated = parse_replace(
    parse_replace(text, "8:bindings1:1", "8:bindings1:2"),
    binding,
    binding + binding,
  )
  assert_eq(ModelIdentity::parse(duplicated), None)
  // Same ordinals, another name.
  let same_key = parse_replace(
    parse_replace(text, "8:bindings1:1", "8:bindings1:2"),
    binding,
    binding + "10:binding/v11:33:b#11:01:0",
  )
  assert_eq(ModelIdentity::parse(same_key), None)
  // An empty name, a binding with four fields, a non-numeric ordinal.
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, binding, "10:binding/v11:30:1:01:0"),
    ),
    None,
  )
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, binding, "10:binding/v11:43:a#01:01:01:0"),
    ),
    None,
  )
  assert_eq(
    ModelIdentity::parse(
      parse_replace(text, binding, "10:binding/v11:33:a#01:x1:0"),
    ),
    None,
  )
  // More bindings than the model's own limit.
  let bindings = Array::makei(13, i => {
    BindingDescriptor::new(name="v\{i}", function_ordinal=0, binder_ordinal=i)
  })
  let over : ModelIdentity = Program(
    source_snapshot_id="s",
    target="native",
    declaration="d",
    kind="k",
    semantic_version="v",
    max_variables=12,
    evaluation_budget=1,
    assumptions=[],
    binding_domain=bindings,
  )
  assert_eq(ModelIdentity::parse(over.text()), None)
}

///|
test "a program identity needs a snapshot, target and declaration" {
  for
    identity in [
      Program(
        source_snapshot_id="",
        target="native",
        declaration="d",
        kind="k",
        semantic_version="v",
        max_variables=12,
        evaluation_budget=1,
        assumptions=[],
        binding_domain=[],
      ),
      Program(
        source_snapshot_id="s",
        target="native",
        declaration="",
        kind="k",
        semantic_version="v",
        max_variables=12,
        evaluation_budget=1,
        assumptions=[],
        binding_domain=[],
      ),
      Abstract(
        namespace_name="",
        kind="k",
        max_variables=12,
        evaluation_budget=1,
        assumptions=[],
        binding_domain=[],
      ),
    ] {
    assert_eq(ModelIdentity::parse(identity.text()), None)
  }
}
