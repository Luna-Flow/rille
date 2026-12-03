// The implementation under test: a map lookup.
//
// The verification fixture asks whether this lookup agrees with an independent
// linear scan. The reference never calls `Map`, so it cannot inherit a bug
// from it.

///|
/// The lookup under test.
pub fn lookup(table : Map[Int, Int], key : Int) -> Int? {
  table.get(key)
}

///|
/// The independent reference: a linear scan over the inserted pairs.
pub fn linear(
  keys : Array[Int],
  values : Array[Int],
  key : Int,
) -> Int? {
  let mut i = 0
  while i < keys.length() {
    if keys[i] == key {
      return Some(values[i])
    }
    i += 1
  }
  None
}

///|
/// A fixed-seed LCG, so a failure is reproducible.
pub fn next(seed : UInt32) -> UInt32 {
  seed * 1664525U + 1013904223U
}
