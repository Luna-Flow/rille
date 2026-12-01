///|
/// The arguments after the script: Node.js passes its own path, then the
/// script's.
fn program_args(args : Array[String]) -> ArrayView[String] {
  if args.length() > 1 {
    args[2:]
  } else {
    args[0:0]
  }
}
