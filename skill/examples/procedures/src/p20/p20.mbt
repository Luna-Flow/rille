// P20: a trailing bound after a suffix search, modelled on the loop shape of
// `replace_all`: find `pat` in the current suffix, check that the match fits,
// count it and continue after it. Whether the check `end + k <= n` is
// redundant depends on the contract of the search.

///|
/// The strong search: the index of the first full occurrence of `pat` in
/// `text[from:]`, relative to `from`. Contract: a returned `i` satisfies
/// `0 <= i` and `from + i + pat.length() <= text.length()`.
pub fn find_full(
  text : Array[Int32],
  from : Int32,
  pat : Array[Int32],
) -> Int32? {
  let k = pat.length()
  let mut i = 0
  while from + i + k <= text.length() {
    let mut j = 0
    while j < k && text[from + i + j] == pat[j] {
      j += 1
    }
    if j == k {
      return Some(i)
    }
    i += 1
  }
  None
}

///|
/// A weaker search: the first position in the suffix whose element equals
/// `pat[0]`. It promises only `from + i < text.length()`, so a match may run
/// past the end.
pub fn find_head(
  text : Array[Int32],
  from : Int32,
  pat : Array[Int32],
) -> Int32? {
  let mut i = 0
  while from + i < text.length() {
    if text[from + i] == pat[0] {
      return Some(i)
    }
    i += 1
  }
  None
}

///|
/// Non-overlapping occurrences, with the trailing bound checked. An empty
/// pattern is routed separately and counts nothing.
pub fn count_guarded(
  text : Array[Int32],
  pat : Array[Int32],
  find : (Array[Int32], Int32, Array[Int32]) -> Int32?,
) -> Int32 {
  let n = text.length()
  let k = pat.length()
  if k == 0 {
    return 0
  }
  let mut from = 0
  let mut count = 0
  while from <= n {
    match find(text, from, pat) {
      None => break
      Some(i) => {
        let end = from + i
        guard end + k <= n else { break }
        count += 1
        from = end + k
      }
    }
  }
  count
}

///|
/// The proposed patch: the same loop without the trailing bound.
pub fn count_unguarded(
  text : Array[Int32],
  pat : Array[Int32],
  find : (Array[Int32], Int32, Array[Int32]) -> Int32?,
) -> Int32 {
  let n = text.length()
  let k = pat.length()
  if k == 0 {
    return 0
  }
  let mut from = 0
  let mut count = 0
  while from <= n {
    match find(text, from, pat) {
      None => break
      Some(i) => {
        count += 1
        from = from + i + k
      }
    }
  }
  count
}

///|
/// A faulty alternative: the suffix advances by one instead of past the match,
/// so it counts overlapping occurrences.
pub fn count_advance_one(text : Array[Int32], pat : Array[Int32]) -> Int32 {
  let n = text.length()
  let k = pat.length()
  if k == 0 {
    return 0
  }
  let mut from = 0
  let mut count = 0
  while from <= n {
    match find_full(text, from, pat) {
      None => break
      Some(i) => {
        let end = from + i
        guard end + k <= n else { break }
        count += 1
        from = end + 1
      }
    }
  }
  count
}
