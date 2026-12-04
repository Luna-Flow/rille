// P30: two callers repeat the fragment "advance the counter, then store the
// key with the new value". One caller stops at an empty key, the other skips
// it. An extraction must keep both the order of effects and each caller's
// exit.

///|
/// The state both callers share; `trace` records every effect in order.
pub struct Sink {
  trace : Array[String]
  mut counter : Int32
}

///|
pub fn Sink::new() -> Sink {
  { trace: [], counter: 0, }
}

///|
fn advance(s : Sink) -> Int32 {
  s.counter += 1
  s.trace.push("advance")
  s.counter
}

///|
fn store(s : Sink, key : String, value : Int32) -> Unit {
  s.trace.push("store \{key}=\{value}")
}

///|
/// Stops at the first empty key and returns how many keys it stored.
pub fn store_until_empty(s : Sink, keys : Array[String]) -> Int32 {
  let mut stored = 0
  for key in keys {
    if key == "" {
      return stored
    }
    let value = advance(s)
    store(s, key, value)
    stored += 1
  }
  stored
}

///|
/// Skips empty keys and returns how many keys it stored.
pub fn store_skipping_empty(s : Sink, keys : Array[String]) -> Int32 {
  let mut stored = 0
  for key in keys {
    if key == "" {
      continue
    }
    let value = advance(s)
    store(s, key, value)
    stored += 1
  }
  stored
}

///|
/// The extracted helper: the shared fragment, in its original order. It
/// reports whether it stored, and leaves the exit to the caller.
fn store_next(s : Sink, key : String) -> Bool {
  if key == "" {
    return false
  }
  let value = advance(s)
  store(s, key, value)
  true
}

///|
/// The first caller after extraction: the exit stays here.
pub fn store_until_empty_extracted(s : Sink, keys : Array[String]) -> Int32 {
  let mut stored = 0
  for key in keys {
    if !store_next(s, key) {
      return stored
    }
    stored += 1
  }
  stored
}

///|
/// The second caller after extraction.
pub fn store_skipping_empty_extracted(s : Sink, keys : Array[String]) -> Int32 {
  let mut stored = 0
  for key in keys {
    if store_next(s, key) {
      stored += 1
    }
  }
  stored
}

///|
/// Faulty alternative 1: the helper reads the counter before advancing it, so
/// the stored value and the effect order change.
fn store_next_reordered(s : Sink, key : String) -> Bool {
  if key == "" {
    return false
  }
  store(s, key, s.counter)
  let _ = advance(s)
  true
}

///|
pub fn store_until_empty_reordered(s : Sink, keys : Array[String]) -> Int32 {
  let mut stored = 0
  for key in keys {
    if !store_next_reordered(s, key) {
      return stored
    }
    stored += 1
  }
  stored
}

///|
/// Faulty alternative 2: the first caller rewritten over the helper, but the
/// empty-key exit was treated as the helper's local return, so the caller
/// continues past it.
pub fn store_until_empty_lost_exit(s : Sink, keys : Array[String]) -> Int32 {
  let mut stored = 0
  for key in keys {
    if store_next(s, key) {
      stored += 1
    }
  }
  stored
}
