// The expected counts are written by hand for each input (non-overlapping
// occurrences, left to right), not computed by the code under test.

///|
let cases : Array[(Array[Int32], Array[Int32], Int32)] = [
  ([], [1], 0), // empty text
  ([2, 3], [1], 0), // no match
  ([1], [1], 1), // one-element pattern, exact fit
  ([1, 2], [1, 2], 1), // exact fit of the whole text
  ([0, 0, 1, 2], [1, 2], 1), // last legal position
  ([1, 2, 1, 2, 1, 2], [1, 2], 3), // repeated suffix update
  ([1, 1, 1], [1, 1], 1), // overlapping occurrences count once
  ([1, 2, 3], [], 0), // empty pattern, routed separately
]

///|
test "with the full-match search the bound is redundant" {
  for case in cases {
    let (text, pat, expected) = case
    assert_eq(@p20.count_guarded(text, pat, @p20.find_full), expected)
    assert_eq(@p20.count_unguarded(text, pat, @p20.find_full), expected)
  }
}

///|
test "with the weaker search the bound is necessary" {
  // Negative control: the same loop over a search whose contract does not
  // give `end + k <= n`. Witness: a head match at the last position.
  let text = [1, 2, 1]
  let pat = [1, 2]
  assert_eq(@p20.count_guarded(text, pat, @p20.find_head), 1)
  assert_eq(@p20.count_unguarded(text, pat, @p20.find_head), 2)
  // Adjacent boundary: without a trailing head match they agree.
  assert_eq(@p20.count_unguarded([1, 2, 3], pat, @p20.find_head), 1)
}

///|
test "a mutant of the suffix advance is detected" {
  // Witness: two overlapping occurrences. The control without overlap does
  // not distinguish the mutant.
  assert_eq(@p20.count_advance_one([1, 1, 1], [1, 1]), 2)
  assert_true(@p20.count_advance_one([1, 1, 1], [1, 1]) != 1)
  assert_eq(@p20.count_advance_one([1, 2, 1, 2], [1, 2]), 2)
}
