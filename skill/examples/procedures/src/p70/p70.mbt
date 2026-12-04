// P70: a regression. `last_index_before_fix` is the pre-fix baseline, kept
// here only so the regression test can show it fails the oracle; the loop
// stops before index 0. `last_index` is the correction.

///|
/// The baseline: the last index of `x` in `xs`, scanning backward.
pub fn last_index_before_fix(xs : Array[Int32], x : Int32) -> Int32? {
  let mut i = xs.length() - 1
  while i > 0 {
    if xs[i] == x {
      return Some(i)
    }
    i -= 1
  }
  None
}

///|
/// The correction: the scan includes index 0.
pub fn last_index(xs : Array[Int32], x : Int32) -> Int32? {
  let mut i = xs.length() - 1
  while i >= 0 {
    if xs[i] == x {
      return Some(i)
    }
    i -= 1
  }
  None
}
