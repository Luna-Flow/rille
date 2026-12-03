// P60: two passes over one buffer. Pass A doubles every element of `src` into
// `out`; pass B reads `out`. Fusing them interleaves A and B per index.

///|
/// Two passes, B reading the next element A wrote: `res[i] = out[i] +
/// out[i + 1]`, with the missing neighbour of the last element read as 0.
pub fn two_pass_next(src : Array[Int32], trace : Array[String]) -> Array[Int32] {
  let n = src.length()
  let out = Array::make(n, 0)
  for i in 0..<n {
    trace.push("A\{i}")
    out[i] = src[i] * 2
  }
  let res = Array::make(n, 0)
  for i in 0..<n {
    trace.push("B\{i}")
    res[i] = out[i] + (if i + 1 < n { out[i + 1] } else { 0 })
  }
  res
}

///|
/// The fused loop for the same computation: B at index i now runs before A
/// has written index i + 1. A faulty alternative.
pub fn fused_next(src : Array[Int32], trace : Array[String]) -> Array[Int32] {
  let n = src.length()
  let out = Array::make(n, 0)
  let res = Array::make(n, 0)
  for i in 0..<n {
    trace.push("A\{i}")
    out[i] = src[i] * 2
    trace.push("B\{i}")
    res[i] = out[i] + (if i + 1 < n { out[i + 1] } else { 0 })
  }
  res
}

///|
/// Two passes where B reads only the element A just wrote: `res[i] = out[i] +
/// 1`.
pub fn two_pass_same(src : Array[Int32], trace : Array[String]) -> Array[Int32] {
  let n = src.length()
  let out = Array::make(n, 0)
  for i in 0..<n {
    trace.push("A\{i}")
    out[i] = src[i] * 2
  }
  let res = Array::make(n, 0)
  for i in 0..<n {
    trace.push("B\{i}")
    res[i] = out[i] + 1
  }
  res
}

///|
/// Its fusion: valid for the result, with a different effect order.
pub fn fused_same(src : Array[Int32], trace : Array[String]) -> Array[Int32] {
  let n = src.length()
  let out = Array::make(n, 0)
  let res = Array::make(n, 0)
  for i in 0..<n {
    trace.push("A\{i}")
    out[i] = src[i] * 2
    trace.push("B\{i}")
    res[i] = out[i] + 1
  }
  res
}
