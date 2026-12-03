pub fn same_name(x : Int) -> Int {
  if x < 0 {
    -x
  } else {
    x
  }
}

pub fn caller(x : Int) -> Int {
  @alpha.helper(x) + same_name(x)
}
