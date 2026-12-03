// Two bounded Boolean situations the v0.0.4 model could not describe: a local
// alias of a Bool expression, and a condition that sits under a decided branch.
// Both conditions in each function have the same text, which is what makes them
// one `structural/repeated_condition_text` candidate.

/// The same text names two different bindings: `is_enabled` is a local alias of
/// `alpha_flag` in the first scope and of `beta_flag` in the second. The alias
/// is substituted, so the pair is refuted with a counterexample instead of
/// being reported as outside the subset.
pub fn aliased_pair(
  alpha_flag : Bool,
  beta_flag : Bool,
  flag : Bool,
) -> Int {
  let mut total = 0
  if flag {
    let is_enabled = alpha_flag
    if is_enabled {
      total = 1
    }
  }
  if flag {
    let is_enabled = beta_flag
    if is_enabled {
      total = 2
    }
  }
  total
}

/// The same condition under two different paths. Each occurrence may assume the
/// branch decisions above it, which is what the equivalence claim is stated
/// against.
pub fn path_pair(alpha_flag : Bool, beta_flag : Bool, flag : Bool) -> Int {
  let mut total = 0
  if flag {
    if alpha_flag && beta_flag {
      total = 1
    }
  }
  if flag {
    if alpha_flag && beta_flag {
      total = 2
    }
  }
  total
}
