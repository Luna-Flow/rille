// Three functions that look alike and are not.
//
// The first repeats one stable predicate. The second repeats one *text* whose
// value changes between the two tests. The third is the rewrite someone might
// apply to the first, and would be wrong to apply to the second.

///|
/// The same stable predicate, twice.
pub fn repeated(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut n = 0
  if alpha_flag && beta_flag {
    n += 1
  }
  if alpha_flag && beta_flag {
    n += 2
  }
  n
}

///|
/// The same condition text, but `enabled` is reassigned between the tests.
pub fn state_changes(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut enabled = alpha_flag
  let mut n = 0
  if enabled && alpha_flag {
    n += 1
  }
  enabled = beta_flag
  if enabled && alpha_flag {
    n += 2
  }
  n
}

///|
/// The rewrite that is correct for `repeated` and wrong for `state_changes`.
pub fn repeated_rewrite(alpha_flag : Bool, beta_flag : Bool) -> Int {
  if alpha_flag && beta_flag {
    3
  } else {
    0
  }
}
