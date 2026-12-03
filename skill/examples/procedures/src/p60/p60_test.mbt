// Expected arrays and traces are written by hand.

///|
fn run(
  f : (Array[Int32], Array[String]) -> Array[Int32],
  src : Array[Int32],
) -> (Array[Int32], Array[String]) {
  let trace : Array[String] = []
  let res = f(src, trace)
  (res, trace)
}

///|
test "a forward dependence breaks fusion at length 2" {
  // Witness [3, 5]: out = [6, 10]. Two passes: res[0] = 6 + 10. Fused: B0
  // reads out[1] before A1 wrote it.
  assert_eq(
    run(@p60.two_pass_next, [3, 5]),
    ([16, 10], ["A0", "A1", "B0", "B1"]),
  )
  assert_eq(run(@p60.fused_next, [3, 5]), ([6, 10], ["A0", "B0", "A1", "B1"]))
  assert_true(
    run(@p60.fused_next, [3, 5]).0 != run(@p60.two_pass_next, [3, 5]).0,
  )
  // Boundaries: empty and one element do not distinguish the two results.
  assert_eq(run(@p60.fused_next, []).0, run(@p60.two_pass_next, []).0)
  assert_eq(run(@p60.fused_next, [3]).0, [6])
  assert_eq(run(@p60.two_pass_next, [3]).0, [6])
}

///|
test "without the dependence the result survives fusion, the order does not" {
  for src in [[], [3], [3, 5], [1, 2, 3]] {
    let expected = src.map(x => x * 2 + 1)
    assert_eq(run(@p60.two_pass_same, src).0, expected)
    assert_eq(run(@p60.fused_same, src).0, expected)
  }
  // Control: the effect order differs from two elements on, so a caller that
  // observes it would still reject the fusion.
  assert_eq(run(@p60.fused_same, [3, 5]).1, ["A0", "B0", "A1", "B1"])
  assert_true(
    run(@p60.fused_same, [3, 5]).1 != run(@p60.two_pass_same, [3, 5]).1,
  )
}
