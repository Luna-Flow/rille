// The oracle is an independent forward scan that remembers the last match;
// it shares no loop with the code under test.

///|
fn oracle(xs : Array[Int32], x : Int32) -> Int32? {
  let mut last : Int32? = None
  for i, v in xs {
    if v == x {
      last = Some(i)
    }
  }
  last
}

///|
/// Every array of length 0 to 4 over {0, 1}.
fn all_arrays() -> Array[Array[Int32]] {
  let result : Array[Array[Int32]] = [[]]
  let mut frontier : Array[Array[Int32]] = [[]]
  for _ in 0..<4 {
    let next : Array[Array[Int32]] = []
    for xs in frontier {
      for v in [0, 1] {
        let ys = xs.copy()
        ys.push(v)
        next.push(ys)
      }
    }
    for ys in next {
      result.push(ys)
    }
    frontier = next
  }
  result
}

///|
test "the oracle states the witness independently" {
  assert_eq(oracle([1, 0], 1), Some(0))
  assert_eq(oracle([], 1), None)
  assert_eq(oracle([1, 1], 1), Some(1))
}

///|
test "regression: the corrected scan agrees with the oracle exhaustively" {
  let arrays = all_arrays()
  assert_eq(arrays.length(), 31)
  for xs in arrays {
    for x in [0, 1, 2] {
      assert_eq(@p70.last_index(xs, x), oracle(xs, x))
    }
  }
  // The witness, named.
  assert_eq(@p70.last_index([1, 0], 1), Some(0))
}

///|
test "the baseline fails the same oracle on the witness only" {
  // Witness: the only match at index 0.
  assert_eq(@p70.last_index_before_fix([1, 0], 1), None)
  assert_true(@p70.last_index_before_fix([1, 0], 1) != oracle([1, 0], 1))
  // Controls: a match after index 0, and no match, do not distinguish it.
  assert_eq(@p70.last_index_before_fix([0, 1], 1), oracle([0, 1], 1))
  assert_eq(@p70.last_index_before_fix([0, 0], 1), oracle([0, 0], 1))
  // How many of the exhaustive cases expose the defect: exactly those whose
  // only match is at index 0. For x in {0, 1} and each length 1 to 4 there is
  // one such array (xs[0] = x, every other element the other value); x = 2
  // never matches. 2 * 4 = 8.
  let mut exposing = 0
  for xs in all_arrays() {
    for x in [0, 1, 2] {
      if @p70.last_index_before_fix(xs, x) != oracle(xs, x) {
        exposing += 1
      }
    }
  }
  assert_eq(exposing, 8)
}
