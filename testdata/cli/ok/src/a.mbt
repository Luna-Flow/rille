///|
fn f(x : Int) -> Int {
  if x > 0 {
    1
  } else {
    0
  }
}

///|
fn twice() -> Unit {
  ()
}

///|
extern "c" fn stub() -> Unit = "stub"
