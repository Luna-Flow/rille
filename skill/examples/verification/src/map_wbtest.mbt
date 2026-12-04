// The oracle: an independent linear scan. Every expectation comes from it, not
// from the code under test.

///|
/// The table and the parallel arrays the oracle reads: `key = i * 3`,
/// `value = i * 7 + 1` for `i` in `0..<32`.
fn fixture() -> (Map[Int32, Int32], Array[Int32], Array[Int32]) {
  let keys : Array[Int32] = []
  let values : Array[Int32] = []
  for i in 0..<32 {
    keys.push(i * 3)
    values.push(i * 7 + 1)
  }
  let table : Map[Int32, Int32] = Map([])
  for j in 0..<keys.length() {
    table[keys[j]] = values[j]
  }
  (table, keys, values)
}

///|
/// The probe keys: every inserted key (the zero key first), a missing key, a
/// negative key and 100 deterministic pseudo-random keys.
fn probe_keys(keys : Array[Int32]) -> Array[Int32] {
  let probes = keys.copy()
  probes.push(1)
  probes.push(-3)
  let mut seed = 12345U
  for _ in 0..<100 {
    seed = next(seed)
    probes.push((seed % 120U).reinterpret_as_int() - 20)
  }
  probes
}

///|
/// How many probe keys `f` answers differently from the oracle.
fn mismatches(f : (Map[Int32, Int32], Int32) -> Int32?) -> Int32 {
  let (table, keys, values) = fixture()
  let mut count = 0
  for key in probe_keys(keys) {
    if f(table, key) != linear(keys, values, key) {
      count += 1
    }
  }
  count
}

///|
test "map lookup agrees with an independent linear scan" {
  assert_eq(mismatches(lookup), 0)
  // Two values the oracle states independently of `lookup`.
  let (table, keys, values) = fixture()
  assert_eq(linear(keys, values, 0), Some(1))
  assert_eq(lookup(table, 0), Some(1))
  assert_eq(linear(keys, values, -3), None)
  assert_eq(lookup(table, -3), None)
}

///|
test "the same oracle rejects faulty lookups" {
  // Faulty alternatives, defined here and never shipped: one loses the zero
  // key, one reads the neighbouring key. The check that accepts `lookup`
  // must reject each of them, and on the named witness.
  let drops_zero = fn(table : Map[Int32, Int32], key : Int32) -> Int32? {
    if key == 0 {
      None
    } else {
      table.get(key)
    }
  }
  let off_by_one = fn(table : Map[Int32, Int32], key : Int32) -> Int32? {
    table.get(key + 3)
  }
  let (table, keys, values) = fixture()
  assert_true(mismatches(drops_zero) > 0)
  assert_true(drops_zero(table, 0) != linear(keys, values, 0))
  assert_true(mismatches(off_by_one) > 0)
  assert_true(off_by_one(table, 3) != linear(keys, values, 3))
}
