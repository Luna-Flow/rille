// P40: two real use sites clamp a value into a range; a third, nearby
// function wraps an angle instead. The shared law is "clamp into [lo, hi]";
// the near-miss does not obey it and must stay separate.

///|
/// Use site 1: a percentage, before the abstraction.
pub fn percent_before(x : Int32) -> Int32 {
  if x < 0 {
    0
  } else if x > 100 {
    100
  } else {
    x
  }
}

///|
/// Use site 2: a byte value, before the abstraction.
pub fn byte_before(x : Int32) -> Int32 {
  if x < 0 {
    0
  } else if x > 255 {
    255
  } else {
    x
  }
}

///|
/// The near-miss: an angle in degrees wraps into [0, 360); it does not clamp.
pub fn wrap_degrees(x : Int32) -> Int32 {
  let r = x % 360
  if r < 0 {
    r + 360
  } else {
    r
  }
}

///|
/// The private helper the two use sites share. Precondition: `lo <= hi`.
/// Law: the result is in [lo, hi], equals `x` when `x` is, and clamping twice
/// is clamping once.
pub fn clamp(x : Int32, lo : Int32, hi : Int32) -> Int32 {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
pub fn percent(x : Int32) -> Int32 {
  clamp(x, 0, 100)
}

///|
pub fn byte(x : Int32) -> Int32 {
  clamp(x, 0, 255)
}

///|
/// A faulty helper: it treats `hi` as exclusive.
pub fn clamp_exclusive(x : Int32, lo : Int32, hi : Int32) -> Int32 {
  if x < lo {
    lo
  } else if x >= hi {
    hi - 1
  } else {
    x
  }
}
