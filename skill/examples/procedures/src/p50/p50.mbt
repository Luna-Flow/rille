// P50: `if a { if b { X } else { Y } } else { Z }; tail`. The conditions are
// calls that record their evaluation, so short circuits and evaluation counts
// are observable.

///|
fn test_a(a : Bool, trace : Array[String]) -> Bool {
  trace.push("a")
  a
}

///|
fn test_b(b : Bool, trace : Array[String]) -> Bool {
  trace.push("b")
  b
}

///|
/// The original nesting.
pub fn nested(a : Bool, b : Bool, trace : Array[String]) -> Unit {
  if test_a(a, trace) {
    if test_b(b, trace) {
      trace.push("X")
    } else {
      trace.push("Y")
    }
  } else {
    trace.push("Z")
  }
  trace.push("tail")
}

///|
/// A valid flattening: the outer test inverted into the first arm. Each
/// condition is evaluated at most once and `tail` runs on every path.
pub fn flattened(a : Bool, b : Bool, trace : Array[String]) -> Unit {
  if !test_a(a, trace) {
    trace.push("Z")
  } else if test_b(b, trace) {
    trace.push("X")
  } else {
    trace.push("Y")
  }
  trace.push("tail")
}

///|
/// Faulty alternative 1: a guard clause that returns early and skips `tail`.
pub fn early_return(a : Bool, b : Bool, trace : Array[String]) -> Unit {
  if !test_a(a, trace) {
    trace.push("Z")
    return
  }
  if test_b(b, trace) {
    trace.push("X")
  } else {
    trace.push("Y")
  }
  trace.push("tail")
}

///|
/// Faulty alternative 2: the conjunction form that tests `a` again in the
/// second arm.
pub fn conjunction(a : Bool, b : Bool, trace : Array[String]) -> Unit {
  if test_a(a, trace) && test_b(b, trace) {
    trace.push("X")
  } else if test_a(a, trace) {
    trace.push("Y")
  } else {
    trace.push("Z")
  }
  trace.push("tail")
}
