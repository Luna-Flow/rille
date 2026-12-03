// Two functions with the same Boolean domain (one immutable `is_enabled`), so their
// models differ only by declaration, and a function whose conditions have no
// variables at all.

///|
pub fn first(is_enabled : Bool) -> Int {
  if is_enabled {
    return 1
  }
  if is_enabled {
    return 2
  }
  0
}

///|
pub fn second(is_enabled : Bool) -> Int {
  if is_enabled {
    return 3
  }
  if is_enabled {
    return 4
  }
  0
}

///|
pub fn empty_domain() -> Int {
  let local_value = true
  if local_value {
    return 1
  }
  let local_value = false
  if local_value {
    return 2
  }
  0
}
