///|
/// The arguments after the program name: the host passes the program first.
fn program_args(args : Array[String]) -> ArrayView[String] {
  if args.length() > 0 {
    args[1:]
  } else {
    args[:]
  }
}
