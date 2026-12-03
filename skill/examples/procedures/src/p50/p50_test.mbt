// The path table, written by hand: a=false never evaluates b.

///|
let paths : Array[(Bool, Bool, Array[String])] = [
  (false, false, ["a", "Z", "tail"]),
  (false, true, ["a", "Z", "tail"]),
  (true, false, ["a", "b", "Y", "tail"]),
  (true, true, ["a", "b", "X", "tail"]),
]

///|
fn run(
  f : (Bool, Bool, Array[String]) -> Unit,
  a : Bool,
  b : Bool,
) -> Array[String] {
  let trace : Array[String] = []
  f(a, b, trace)
  trace
}

///|
test "the flattening keeps every path, short circuit and the tail" {
  for path in paths {
    let (a, b, expected) = path
    assert_eq(run(@p50.nested, a, b), expected)
    assert_eq(run(@p50.flattened, a, b), expected)
  }
}

///|
test "an early return is detected on the outer-false path" {
  // Witness a = false: the tail is skipped.
  assert_eq(run(@p50.early_return, false, false), ["a", "Z"])
  assert_true(
    run(@p50.early_return, false, false) != run(@p50.nested, false, false),
  )
  // Control: on a = true it agrees, so those paths alone would not reject it.
  assert_eq(run(@p50.early_return, true, true), run(@p50.nested, true, true))
}

///|
test "a second evaluation of the outer test is detected by its count" {
  // Witness a = true, b = false: `a` is evaluated twice; the arm reached is
  // the same, so only the trace shows it.
  assert_eq(run(@p50.conjunction, true, false), ["a", "b", "a", "Y", "tail"])
  assert_true(
    run(@p50.conjunction, true, false) != run(@p50.nested, true, false),
  )
  assert_eq(run(@p50.conjunction, true, true), run(@p50.nested, true, true))
}
