///|
fn twice() -> Unit {
  ()
}

///|
struct S {}

///|
fn S::method(self : S) -> Unit {
  ignore(self)
}
