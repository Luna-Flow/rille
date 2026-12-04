// Expected values are written from the source by hand, not computed by any of
// the functions under test.

///|
fn run(
  f : (Bool, Bool, Array[String]) -> Int32,
  ready : Bool,
  enabled : Bool,
) -> (Int32, Array[String]) {
  let trace : Array[String] = []
  let result = f(ready, enabled, trace)
  (result, trace)
}

///|
/// The four valuations of (ready, enabled), each with the expected result and
/// trace of the immutable function.
let immutable_table : Array[(Bool, Bool, Int32, Array[String])] = [
  (false, false, 0, []),
  (false, true, 0, []),
  (true, false, 0, []),
  (true, true, 3, ["a", "b"]),
]

///|
test "immutable: the merge preserves result and trace on all valuations" {
  for row in immutable_table {
    let (ready, enabled, result, trace) = row
    assert_eq(run(@p10.twice_immutable, ready, enabled), (result, trace))
    assert_eq(run(@p10.merged, ready, enabled), (result, trace))
  }
}

///|
test "mutable: the second test reads the reassigned value" {
  // Negative control: same condition text, different reaching definition.
  assert_eq(run(@p10.twice_mutable, true, true), (1, ["a"]))
  assert_eq(run(@p10.twice_mutable, true, false), (0, []))
  assert_eq(run(@p10.twice_mutable, false, true), (0, []))
}

///|
test "the merge is a faulty alternative for the mutable case" {
  // Witness (true, true): the merge runs the second body, the original does
  // not. The adjacent valuations do not distinguish them.
  assert_true(
    run(@p10.merged, true, true) != run(@p10.twice_mutable, true, true),
  )
  assert_eq(run(@p10.merged, true, false), run(@p10.twice_mutable, true, false))
  assert_eq(run(@p10.merged, false, true), run(@p10.twice_mutable, false, true))
}
