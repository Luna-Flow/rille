// A negative corpus for the evidence profile. Every function here repeats a
// condition text that a text-only rewrite would collapse into one test, and
// every one of those repetitions is unsafe: a value changed, a binding was
// shadowed, a loop joined two definitions, an unknown call intervened, or the
// predicate itself is outside the supported Boolean subset. A scan of this
// module must therefore produce no proven candidate and no transformation
// correctness claim.
//
// The module is never built: it is parsed as source by the analysis, so it
// needs only to be valid MoonBit.

pub fn assigned_between(value : Int, threshold : Int) -> Int {
  let mut current = value
  if current > threshold {
    current = current + 1
  }
  if current > threshold {
    return 1
  }
  0
}

pub fn shadowed_binding(flag : Bool, other : Bool) -> Int {
  if flag && other {
    return 1
  }
  let flag = !flag
  if flag && other {
    return 2
  }
  0
}

pub fn loop_joined(flag : Bool, value : Int) -> Int {
  let mut current = value
  if current > 0 {
    current = current - 1
  }
  while flag {
    if current > 0 {
      return 1
    }
  }
  0
}

pub fn call_between(value : Int) -> Int {
  let mut current = value
  if current > 0 {
    return 1
  }
  current = observe_value(current)
  if current > 0 {
    return 2
  }
  0
}

pub fn different_regions(flag : Bool, value : Int) -> Int {
  let mut other = value > 0
  if flag {
    if flag && other {
      return 1
    }
  } else {
    other = value < 0
    if flag && other {
      return 2
    }
  }
  0
}

pub fn opaque_predicate(value : Int) -> Int {
  if value > 0 {
    return 1
  }
  if value > 0 {
    return 2
  }
  0
}
