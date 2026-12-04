// P10: a repeated predicate. The same condition text is tested twice; whether
// the two tests can be merged depends on whether they read the same value.
// (The repeated-condition rule counts a condition of 8 or more normalized
// characters, so the condition is a conjunction, not a single name.)

///|
/// The immutable case: both operands are parameters, so both tests read the
/// same values.
pub fn twice_immutable(
  ready : Bool,
  enabled : Bool,
  trace : Array[String],
) -> Int32 {
  let mut count = 0
  if ready && enabled {
    trace.push("a")
    count += 1
  }
  if ready && enabled {
    trace.push("b")
    count += 2
  }
  count
}

///|
/// The same text over a mutable binding that the first branch assigns: the
/// second test reads another definition of `ready`.
pub fn twice_mutable(
  ready0 : Bool,
  enabled : Bool,
  trace : Array[String],
) -> Int32 {
  let mut ready = ready0
  let mut count = 0
  if ready && enabled {
    trace.push("a")
    count += 1
    ready = false
  }
  if ready && enabled {
    trace.push("b")
    count += 2
  }
  count
}

///|
/// The proposed merge: one test, both bodies in their original order.
pub fn merged(ready : Bool, enabled : Bool, trace : Array[String]) -> Int32 {
  let mut count = 0
  if ready && enabled {
    trace.push("a")
    count += 1
    trace.push("b")
    count += 2
  }
  count
}
