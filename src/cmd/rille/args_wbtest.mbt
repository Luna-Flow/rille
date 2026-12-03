///|
// oracle: A (hand-written expected commands)
test "validate requires a database and refuses unknown options" {
  assert_true(parse_args(["validate", "--db", "out"]) is Ok(Validate(db="out")))
  assert_true(parse_args(["validate"]) is Err("validate: --db is required"))
  assert_true(
    parse_args(["validate", "--db", "out", "--full", "yes"]) is
    Err("validate: unknown option --full"),
  )
}

///|
// oracle: A (hand-written expected commands)
test "graph arguments with defaults" {
  let command = parse_args(["graph", "--module", "lib", "--entry", "f"])
  assert_true(
    command
    is Ok(
      Graph(
        module_root="lib",
        package_path="",
        entry="f",
        depth=1,
        format=Json,
        target="native",
        cut=Width(80),
        ..
      ),
    ),
  )
}

///|
// oracle: A (hand-written expected commands)
test "graph arguments, every option" {
  let command = parse_args([
    "graph", "--module", "lib", "--package", "interval", "--entry", "Binary::pown_ctx",
    "--depth", "3", "--format", "text", "--target", "js", "--width", "120",
  ])
  assert_true(
    command
    is Ok(
      Graph(
        package_path="interval",
        entry="Binary::pown_ctx",
        depth=3,
        format=Text,
        target="js",
        cut=Width(120),
        ..
      ),
    ),
  )
}

///|
// oracle: A (hand-written expected commands)
test "argument errors" {
  assert_true(parse_args(["graph", "--entry", "f"]) is Err(_))
  assert_true(parse_args(["graph", "--module", "m"]) is Err(_))
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--depth", "x"])
    is Err(_),
  )
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--format", "svg"])
    is Err(_),
  )
  assert_true(parse_args(["graph", "--module"]) is Err(_))
  assert_true(parse_args(["parse"]) is Err(_))
  assert_true(parse_args(["frobnicate"]) is Err(_))
  assert_true(parse_args([]) is Ok(Help))
  assert_true(parse_args(["parse", "a", "b"]) is Ok(Parse(dirs=["a", "b"])))
}

///|
// oracle: A (hand-written expected commands)
test "fold and hide options" {
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--fold"])
    is Ok(Graph(fold=true, hide=[], ..)),
  )
  assert_true(
    parse_args([
      "graph", "--module", "m", "--entry", "f", "--hide", "Binary::class,Binary::negative",
    ])
    is Ok(Graph(fold=false, hide=["Binary::class", "Binary::negative"], ..)),
  )
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--hide", " a , , b "])
    is Ok(Graph(hide=["a", "b"], ..)),
  )
}

///|
// oracle: A (hand-written expected format)
test "the tests format" {
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--format", "tests"])
    is Ok(Graph(format=Tests, ..)),
  )
}

///|
// oracle: A (hand-written expected commands)
test "width options" {
  assert_true(
    parse_args([
      "graph", "--no-truncate", "--module", "m", "--entry", "f", "--format", "tests",
    ])
    is Ok(Graph(cut=Full, format=Tests, ..)),
  )
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--no-truncate"])
    is Ok(Graph(cut=Full, ..)),
  )
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--width", "0"])
    is Err(_),
  )
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--width", "wide"])
    is Err(_),
  )
}

///|
// oracle: A (the format names are written by hand here, not taken from
// `parse_format`)
test "help describes every format" {
  for name in ["json", "tests", "text", "mermaid", "dot"] {
    assert_true(parse_format(name) is Some(_))
    assert_true(usage.contains("\n          \{name} "))
  }
  assert_true(parse_format("svg") is None)
}
