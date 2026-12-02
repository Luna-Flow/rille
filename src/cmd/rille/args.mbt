// Command-line arguments, parsed without IO so they can be tested.

///|
/// Output format of `rille graph`.
priv enum Format {
  Json
  Mermaid
  Dot
  Text
  /// The tests only, one per line.
  Tests
}

///|
/// A parsed command line.
priv enum Command {
  /// `rille graph --module <root> --package <path> --entry <name> [--depth N]
  /// [--format F] [--target T] [--width N | --no-truncate] [--fold]
  /// [--hide NAMES]`
  Graph(
    module_root~ : String,
    package_path~ : String,
    entry~ : String,
    depth~ : Int32,
    format~ : Format,
    target~ : String,
    cut~ : @render.Cut,
    fold~ : Bool,
    hide~ : Array[String],
  )
  /// `rille parse <dir>...`: parse every `.mbt` file below the directories.
  Parse(dirs~ : Array[String])
  /// `rille audit --module <root> --package <path> --entry <name>
  /// [--entry <name>...] [--depth N] [--target T]`
  Audit(
    module_root~ : String,
    package_path~ : String,
    entries~ : Array[String],
    depth~ : Int32,
    target~ : String,
  )
  /// `rille help`
  Help
  /// `rille version`, `rille --version`
  Version
}

///|
/// Usage text printed by `rille help` and after an argument error.
let usage : String =
  #|usage:
  #|  rille graph --module <root> --package <path> --entry <name>
  #|              [--depth N] [--format json|mermaid|dot|text|tests]
  #|              [--target T] [--width N | --no-truncate]
  #|              [--fold] [--hide NAMES]
  #|  rille parse <dir>...
  #|  rille audit --module <root> --package <path> --entry <name>
  #|              [--entry <name>...] [--depth N] [--target T]
  #|  rille version
  #|  rille help
  #|
  #|graph   decision graph of <name> (`fn` name or `Type::method`) in the
  #|        package <path> (relative to the module's source directory, "" for
  #|        the root package) of the module at <root>. Calls are followed
  #|        <N> levels deep (default 1). <T> picks target-specific files
  #|        (default native).
  #|        Formats (default json):
  #|          json     the whole graph, schema rille.graph/1; texts never cut
  #|          tests    the tests only, one per line, tab-separated: number,
  #|                   kind, file:line, condition, function
  #|          text     an indented tree of every node, calls included
  #|          mermaid  a Mermaid flowchart
  #|          dot      a Graphviz digraph
  #|        The human formats cut texts at 80 characters; --width N cuts at
  #|        N, --no-truncate not at all (no effect on json).
  #|        On the tests format, --fold collapses a repeated expansion (a
  #|        call whose callee subtree has the same sites and resolutions as
  #|        an earlier one's) to one "same as" line; --hide NAMES is a
  #|        comma-separated list of function names whose tests are not
  #|        listed, ending with a "hidden:" summary. Numbers stay the numbers
  #|        of the full graph.
  #|        Every output names its producer: a "producer" object in json, a
  #|        first comment line in the other formats.
  #|parse   parse every .mbt file below each <dir>; print the failures and
  #|        the count of files parsed and failed.
  #|audit   run the structural rules over every <name> in the package
  #|        <path> of the module at <root>, and print one `rille.audit/1`
  #|        JSON document. One resolver is reused for every entry; a failing
  #|        entry is recorded with its reason and the rest still run.
  #|version the version of rille and the commit it was built from (also
  #|        --version).

///|
fn parse_natural(text : String) -> Int32? {
  if text.length() == 0 || text.length() > 6 {
    return None
  }
  let mut n = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  Some(n)
}

///|
fn parse_format(text : String) -> Format? {
  match text {
    "json" => Some(Json)
    "mermaid" => Some(Mermaid)
    "dot" => Some(Dot)
    "text" => Some(Text)
    "tests" => Some(Tests)
    _ => None
  }
}

///|
/// A comma-separated list of names, trimmed; empty parts are dropped.
fn split_names(text : String) -> Array[String] {
  text
  .split(",")
  .map(s => s.trim().to_owned())
  .filter(s => s.length() > 0)
  .collect()
}

///|
/// Parses the arguments after the program name.
fn parse_args(args : ArrayView[String]) -> Result[Command, String] {
  match args {
    [] | ["help", ..] | ["--help", ..] | ["-h", ..] => Ok(Help)
    ["version", ..] | ["--version", ..] => Ok(Version)
    ["parse", .. dirs] =>
      if dirs.length() == 0 {
        Err("parse: give at least one directory")
      } else {
        Ok(Parse(dirs=dirs.to_owned()))
      }
    ["graph", .. rest] => {
      let mut module_root : String? = None
      let mut package_path : String? = None
      let mut entry : String? = None
      let mut depth = 1
      let mut format = Json
      let mut target = "native"
      let mut cut : @render.Cut = Width(@render.default_width)
      let mut fold = false
      let mut hide : Array[String] = []
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if flag == "--no-truncate" {
          cut = Full
          i += 1
          continue
        }
        if flag == "--fold" {
          fold = true
          i += 1
          continue
        }
        if i + 1 >= rest.length() {
          return Err("graph: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--module" => module_root = Some(value)
          "--package" => package_path = Some(value)
          "--entry" => entry = Some(value)
          "--depth" =>
            depth = match parse_natural(value) {
              Some(n) => n
              None => return Err("graph: --depth needs a number >= 0")
            }
          "--format" =>
            format = match parse_format(value) {
              Some(f) => f
              None => return Err("graph: unknown format \{value}")
            }
          "--target" => target = value
          "--width" =>
            cut = match parse_natural(value) {
              Some(n) if n > 0 => Width(n)
              _ => return Err("graph: --width needs a number > 0")
            }
          "--hide" => hide = split_names(value)
          _ => return Err("graph: unknown option \{flag}")
        }
        i += 2
      }
      match (module_root, entry) {
        (Some(module_root), Some(entry)) =>
          Ok(
            Graph(
              module_root~,
              package_path=package_path.unwrap_or(""),
              entry~,
              depth~,
              format~,
              target~,
              cut~,
              fold~,
              hide~,
            ),
          )
        (None, _) => Err("graph: --module is required")
        (_, None) => Err("graph: --entry is required")
      }
    }
    ["audit", .. rest] => {
      let mut module_root : String? = None
      let mut package_path : String? = None
      let entries : Array[String] = []
      let mut depth = 1
      let mut target = "native"
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("audit: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--module" => module_root = Some(value)
          "--package" => package_path = Some(value)
          "--entry" => entries.push(value)
          "--depth" =>
            depth = match parse_natural(value) {
              Some(n) => n
              None => return Err("audit: --depth needs a number >= 0")
            }
          "--target" => target = value
          _ => return Err("audit: unknown option \{flag}")
        }
        i += 2
      }
      match (module_root, entries.length()) {
        (Some(module_root), n) if n > 0 =>
          Ok(
            Audit(
              module_root~,
              package_path=package_path.unwrap_or(""),
              entries~,
              depth~,
              target~,
            ),
          )
        (None, _) => Err("audit: --module is required")
        _ => Err("audit: --entry is required")
      }
    }
    [other, ..] => Err("unknown command \{other}")
  }
}
