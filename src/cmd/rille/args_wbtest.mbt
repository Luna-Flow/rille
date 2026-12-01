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
      ),
    ),
  )
}

///|
// oracle: A (hand-written expected commands)
test "graph arguments, every option" {
  let command = parse_args([
    "graph", "--module", "lib", "--package", "interval", "--entry", "Binary::pown_ctx",
    "--depth", "3", "--format", "text", "--target", "js",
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
// oracle: A (hand-written expected format)
test "the tests format" {
  assert_true(
    parse_args(["graph", "--module", "m", "--entry", "f", "--format", "tests"])
    is Ok(Graph(format=Tests, ..)),
  )
}
