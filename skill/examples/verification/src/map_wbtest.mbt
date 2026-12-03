// The oracle: an independent linear scan. Every expectation comes from it, not
// from the code under test.

///|
test "map lookup agrees with an independent linear scan" {
  let keys : Array[Int] = []
  let values : Array[Int] = []
  let mut i = 0
  while i < 32 {
    keys.push(i * 3)
    values.push(i * 7 + 1)
    i += 1
  }
  let table : Map[Int, Int] = Map([])
  let mut j = 0
  while j < keys.length() {
    table[keys[j]] = values[j]
    j += 1
  }
  // Every inserted key, including the zero key in slot 0.
  let mut k = 0
  while k < keys.length() {
    assert_eq(lookup(table, keys[k]), linear(keys, values, keys[k]))
    k += 1
  }
  assert_eq(lookup(table, 0), Some(1))
  // A missing key and a negative key.
  assert_eq(lookup(table, 1), linear(keys, values, 1))
  assert_eq(lookup(table, -3), linear(keys, values, -3))
  assert_eq(lookup(table, -3), None)
  // Deterministic pseudo-random keys, some inserted and some not.
  let mut seed = 12345U
  let mut round = 0
  while round < 100 {
    seed = next(seed)
    let key = (seed % 120U).reinterpret_as_int() - 20
    assert_eq(lookup(table, key), linear(keys, values, key))
    round += 1
  }
  // Negative control: a deliberately wrong expectation must be false, so a
  // broken oracle fails loudly instead of agreeing with everything.
  assert_true(lookup(table, 0) != Some(0))
  assert_true(lookup(table, 300) != Some(1))
}
