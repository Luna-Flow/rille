// Expected values are written by hand for each boundary.

///|
test "both use sites keep their results at every boundary" {
  let percent_cases = [
    (-1, 0),
    (0, 0),
    (1, 1),
    (99, 99),
    (100, 100),
    (101, 100),
  ]
  for case in percent_cases {
    let (x, expected) = case
    assert_eq(@p40.percent_before(x), expected)
    assert_eq(@p40.percent(x), expected)
  }
  let byte_cases = [(-1, 0), (0, 0), (254, 254), (255, 255), (256, 255)]
  for case in byte_cases {
    let (x, expected) = case
    assert_eq(@p40.byte_before(x), expected)
    assert_eq(@p40.byte(x), expected)
  }
}

///|
test "the helper obeys its law on a small exhaustive domain" {
  for lo in -2..<=2 {
    for hi in lo..<=2 {
      for x in -4..<=4 {
        let y = @p40.clamp(x, lo, hi)
        assert_true(lo <= y && y <= hi)
        if lo <= x && x <= hi {
          assert_eq(y, x)
        }
        assert_eq(@p40.clamp(y, lo, hi), y)
      }
    }
  }
}

///|
test "the near-miss does not obey the law" {
  // Witness 370: wrapping gives 10, clamping into [0, 359] gives 359.
  assert_eq(@p40.wrap_degrees(370), 10)
  assert_eq(@p40.wrap_degrees(-10), 350)
  assert_eq(@p40.clamp(370, 0, 359), 359)
  assert_true(@p40.wrap_degrees(370) != @p40.clamp(370, 0, 359))
  // Control: inside the range the two agree, so in-range inputs alone would
  // not reject the abstraction.
  assert_eq(@p40.wrap_degrees(42), @p40.clamp(42, 0, 359))
}

///|
test "a faulty helper is rejected at the upper boundary" {
  // Witness x = hi.
  assert_eq(@p40.clamp_exclusive(100, 0, 100), 99)
  assert_true(@p40.clamp_exclusive(100, 0, 100) != @p40.percent_before(100))
  // Control: one below the boundary does not distinguish it.
  assert_eq(@p40.clamp_exclusive(99, 0, 100), @p40.percent_before(99))
}
