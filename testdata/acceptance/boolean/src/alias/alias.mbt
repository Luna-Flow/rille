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

/// The same condition under two different paths. Global predicate equivalence
/// is decided over every valuation of the model, never under the paths; each
/// occurrence's path is a separate, site-local proposition.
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

/// The exact shapes the review asks for, with the short names it uses. A
/// condition text shorter than the rule's minimum is not emitted as a
/// candidate, so these two functions document the semantic facts that the
/// emitted variants below exercise end to end.
///
/// The two `q` conditions project to `a` and `b`, and the paths are `p` and
/// `!p`. Their intersection is empty, which is why a path-conditioned reading
/// of equivalence can call them equal while they are not.
pub fn disjoint(a : Bool, b : Bool, p : Bool) -> Int {
  if p {
    let q = a
    if q {
      1
    } else {
      0
    }
  } else {
    let q = b
    if q {
      2
    } else {
      0
    }
  }
}

/// A satisfiable intersection that still hides the difference: on `a && b` both
/// `q` values agree, but `a` and `b` are not equivalent.
pub fn overlap(a : Bool, b : Bool) -> Int {
  let mut n = 0
  if a {
    let q = a
    if q {
      n += 1
    }
  }
  if b {
    let q = b
    if q {
      n += 2
    }
  }
  n
}

/// The emitted form of `disjoint`: the alias text is long enough for the
/// repeated-condition rule, so the pair really becomes one candidate.
pub fn disjoint_alias(
  alpha_flag : Bool,
  beta_flag : Bool,
  branch_flag : Bool,
) -> Int {
  if branch_flag {
    let local_value = alpha_flag
    if local_value {
      1
    } else {
      0
    }
  } else {
    let local_value = beta_flag
    if local_value {
      2
    } else {
      0
    }
  }
}

/// The emitted form of `overlap`: the intersection of the two paths is
/// satisfiable, and the two aliases still name different parameters.
pub fn overlap_alias(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut total = 0
  if alpha_flag {
    let local_value = alpha_flag
    if local_value {
      total += 1
    }
  }
  if beta_flag {
    let local_value = beta_flag
    if local_value {
      total += 2
    }
  }
  total
}
