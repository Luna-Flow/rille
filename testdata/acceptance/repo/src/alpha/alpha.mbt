pub fn same_name(x : Int) -> Int {
  if x > 0 {
    x
  } else {
    -x
  }
}

pub fn helper(x : Int) -> Int {
  same_name(x) + 1
}
