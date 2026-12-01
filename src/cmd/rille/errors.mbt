// Why a run of rille failed, and the exit status each failure gives.

///|
/// A failed run. Each kind has its own exit status, so a caller can tell
/// them apart without reading the message.
priv suberror CliError {
  /// The arguments are wrong: exit status 2.
  Usage(String)
  /// A file or directory that the command needs cannot be read (missing,
  /// or denied by a sandbox policy): exit status 3.
  Unreadable(String)
  /// A `moon.mod` or `moon.pkg` does not parse or lacks a field: exit
  /// status 4.
  Invalid(String)
  /// `rille parse` found source files with parser reports; the report is
  /// printed as it is: exit status 4.
  SourceErrors(String)
  /// The entry function cannot be drawn: no definition, two or more, an
  /// `extern` stub, or its package outside the module: exit status 5.
  Entry(String)
  /// A defect of rille itself: exit status 1.
  Internal(String)
}

///|
fn CliError::exit_status(self : CliError) -> Int32 {
  match self {
    Internal(_) => 1
    Usage(_) => 2
    Unreadable(_) => 3
    Invalid(_) | SourceErrors(_) => 4
    Entry(_) => 5
  }
}

///|
fn CliError::message(self : CliError) -> String {
  match self {
    Usage(m)
    | Unreadable(m)
    | Invalid(m)
    | SourceErrors(m)
    | Entry(m)
    | Internal(m) => m
  }
}
