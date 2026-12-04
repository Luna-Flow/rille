// The expected traces are written by hand from the source.

///|
fn run(
  f : (@p30.Sink, Array[String]) -> Int32,
  keys : Array[String],
) -> (Int32, Array[String]) {
  let s = @p30.Sink::new()
  let stored = f(s, keys)
  (stored, s.trace)
}

///|
test "both callers keep their exit and effect order after extraction" {
  // Witness: an empty key between two keys.
  let keys = ["x", "", "y"]
  let until : (Int32, Array[String]) = (1, ["advance", "store x=1"])
  let skipping : (Int32, Array[String]) = (
    2,
    ["advance", "store x=1", "advance", "store y=2"],
  )
  assert_eq(run(@p30.store_until_empty, keys), until)
  assert_eq(run(@p30.store_until_empty_extracted, keys), until)
  assert_eq(run(@p30.store_skipping_empty, keys), skipping)
  assert_eq(run(@p30.store_skipping_empty_extracted, keys), skipping)
  // Boundaries: no keys, and an empty key first.
  assert_eq(run(@p30.store_until_empty_extracted, []), (0, []))
  assert_eq(run(@p30.store_until_empty_extracted, ["", "x"]), (0, []))
  assert_eq(
    run(@p30.store_skipping_empty_extracted, ["", "x"]),
    (1, ["advance", "store x=1"]),
  )
}

///|
test "a reordered helper is detected by the trace" {
  // Same count, different stored value and order: the trace is the
  // observable that distinguishes it, the return value is not.
  let (stored, trace) = run(@p30.store_until_empty_reordered, ["x"])
  assert_eq(stored, 1)
  assert_eq(trace, ["store x=0", "advance"])
  assert_true(trace != ["advance", "store x=1"])
}

///|
test "a lost caller exit is detected on the witness only" {
  let keys = ["x", "", "y"]
  assert_true(
    run(@p30.store_until_empty_lost_exit, keys) !=
    run(@p30.store_until_empty, keys),
  )
  // Control: without an empty key the two agree, so this input alone would
  // not reveal the fault.
  assert_eq(
    run(@p30.store_until_empty_lost_exit, ["x", "y"]),
    run(@p30.store_until_empty, ["x", "y"]),
  )
}
