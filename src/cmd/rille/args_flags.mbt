// The shared flag reader and value checks of the command line.

///|
/// The `--flag value` pairs of one subcommand's arguments. Every flag takes the
/// next argument as its value, except the `bare` flags of the command, which
/// take none. A flag at the end without its value is the usage error every
/// subcommand reported before this reader existed: `<command>: <flag> needs a
/// value`.
priv struct FlagReader {
  command : String
  rest : ArrayView[String]
  bare : Array[String]
  mut position : Int32
}

///|
fn FlagReader::new(
  command : String,
  rest : ArrayView[String],
  bare~ : Array[String] = [],
) -> FlagReader {
  { command, rest, bare, position: 0, }
}

///|
/// The next flag and its value (`None` for a bare flag), or `None` when the
/// arguments are exhausted.
fn FlagReader::next(self : FlagReader) -> (String, String?)? raise CliError {
  if self.position >= self.rest.length() {
    return None
  }
  let flag = self.rest[self.position]
  if self.bare.contains(flag) {
    self.position += 1
    return Some((flag, None))
  }
  if self.position + 1 >= self.rest.length() {
    raise Usage("\{self.command}: \{flag} needs a value")
  }
  let value = self.rest[self.position + 1]
  self.position += 2
  Some((flag, Some(value)))
}

///|
/// The value of a required option.
fn required_arg(
  value : String?,
  command : String,
  flag : String,
) -> String raise CliError {
  match value {
    Some(value) => value
    None => raise Usage("\{command}: \{flag} is required")
  }
}

///|
/// A `--flag` value that must be a natural number.
fn natural_arg(
  command : String,
  flag : String,
  value : String,
) -> Int32 raise CliError {
  match parse_natural(value) {
    Some(n) => n
    None => raise Usage("\{command}: \{flag} needs a number >= 0")
  }
}

///|
/// A `--flag` value that must be a positive number.
fn positive_arg(
  command : String,
  flag : String,
  value : String,
) -> Int32 raise CliError {
  match parse_natural(value) {
    Some(n) if n > 0 => n
    _ => raise Usage("\{command}: \{flag} needs a number > 0")
  }
}

///|
/// A paging `--limit`: a number in `1..1000`.
fn limit_arg(
  command : String,
  flag : String,
  value : String,
) -> Int32 raise CliError {
  match parse_natural(value) {
    Some(n) if n > 0 && n <= 1000 => n
    _ => raise Usage("\{command}: \{flag} needs a number in 1..1000")
  }
}
