// The independent oracle for the motivating example: exhaustive enumeration of
// the four Bool inputs, with literal expected values. Nothing here derives an
// expectation from the implementation.

///|
test "the rewrite equals the repeated predicate on every input" {
  let inputs : Array[(Bool, Bool)] = [
    (false, false),
    (false, true),
    (true, false),
    (true, true),
  ]
  for pair in inputs {
    let (a, b) = pair
    assert_eq(repeated(a, b), repeated_rewrite(a, b))
  }
  // The reference is written out, not derived from the implementation.
  assert_eq(repeated(true, true), 3)
  assert_eq(repeated(true, false), 0)
}

///|
test "the rewrite changes state_changes, so the shape is not a proof" {
  // Exhaustive enumeration with literal expected values:
  // enabled = alpha_flag; then enabled = beta_flag before the second test.
  assert_eq(state_changes(true, false), 1)
  assert_eq(state_changes(false, true), 0)
  assert_eq(state_changes(true, true), 3)
  assert_eq(state_changes(false, false), 0)
  // The rewrite returns 0 for (true, false) where state_changes returns 1, so
  // the structural similarity does not license it.
  assert_true(state_changes(true, false) != repeated_rewrite(true, false))
}
