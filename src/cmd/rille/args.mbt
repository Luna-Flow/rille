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
  /// `rille inventory --module <root> --target <target>`
  Inventory(module_root~ : String, target~ : String)
  /// `rille scan --module <root> [--package <path>...] [--file <path>...]
  /// [--entry <name>...] [--depth N] [--target T] [--profile P]
  /// [--findings selected|reachable]`
  Scan(
    module_root~ : String,
    packages~ : Array[String],
    files~ : Array[String],
    entries~ : Array[String],
    depth~ : Int32,
    target~ : String,
    profile~ : @scan.Profile,
    findings~ : @scan.FindingScope,
    out~ : String?,
  )
  /// `rille findings --db <dir> [--rule R] [--package P] [--file F]
  /// [--limit N] [--cursor C] [--max-output-bytes B]`
  Findings(
    db~ : String,
    rule~ : String?,
    package_path~ : String?,
    file~ : String?,
    limit~ : Int32,
    cursor~ : String?,
    max_output_bytes~ : Int32?,
  )
  /// `rille inspect --db <dir> --id <candidate> [--view summary|evidence|graph]
  /// [--max-nodes N] [--max-output-bytes B]`
  Inspect(
    db~ : String,
    id~ : String,
    view~ : String,
    max_nodes~ : Int32,
    max_output_bytes~ : Int32?,
  )
  /// `rille audit --module <root> --package <path> --entry <name>
  /// [--entry <name>...] [--depth N] [--target T]`
  Audit(
    module_root~ : String,
    package_path~ : String,
    entries~ : Array[String],
    depth~ : Int32,
    target~ : String,
  )
  /// `rille validate --db <dir>`
  Validate(db~ : String)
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
  #|  rille inventory --module <root> [--target T]
  #|  rille scan --module <root> [--package <path>...] [--file <path>...]
  #|             [--entry <name>...] [--depth N] [--target T]
  #|             [--profile structural|evidence]
  #|             [--findings selected|reachable] [--out <dir>]
  #|  rille findings --db <dir> [--rule R] [--package P] [--file F]
  #|                  [--limit N] [--cursor C] [--max-output-bytes B]
  #|  rille validate --db <dir>
  #|  rille inspect --db <dir> --id <id> [--view summary|evidence|graph]
  #|                [--max-nodes N] [--max-output-bytes B]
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
  #|inventory
  #|        list every package, file and declaration of the module for a
  #|        target, with test/target exclusions and all diagnostics; print
  #|        one `rille.inventory/1` JSON document.
  #|scan    run the structural rules over the selected entries. Package and
  #|        file selectors choose the reported scope; entry selectors refine
  #|        it. No selector means every eligible entry. Ambiguous selectors
  #|        are errors with their candidates. `--profile structural` keeps
  #|        the v0.0.3 analysis; `--findings selected` restricts reported
  #|        findings without restricting resolution.
  #|validate
  #|        check every stored artifact of the dataset <dir> against the
  #|        manifest, recompute its identities and statistics, and exit
  #|        nonzero on any inconsistency. `findings` checks only metadata;
  #|        `inspect` checks the artifacts it reads.
  #|findings
  #|        query a stored dataset with bounded, deterministic results; the
  #|        cursor is tied to the dataset snapshot. Filters: --rule, --package,
  #|        --file. Default --limit 20.
  #|inspect
  #|        read one candidate: summary, its evidence records, or a bounded
  #|        local graph excerpt (default --view summary, --max-nodes 80).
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
    ["inventory", .. rest] => {
      let mut module_root : String? = None
      let mut target = "native"
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("inventory: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--module" => module_root = Some(value)
          "--target" => target = value
          _ => return Err("inventory: unknown option \{flag}")
        }
        i += 2
      }
      match module_root {
        Some(module_root) => Ok(Inventory(module_root~, target~))
        None => Err("inventory: --module is required")
      }
    }
    ["scan", .. rest] => {
      let mut module_root : String? = None
      let packages : Array[String] = []
      let files : Array[String] = []
      let entries : Array[String] = []
      let mut depth = 1
      let mut target = "native"
      let mut profile = @scan.Profile::Structural
      let mut findings = @scan.FindingScope::Selected
      let mut out : String? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("scan: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--module" => module_root = Some(value)
          "--package" => packages.push(value)
          "--file" => files.push(value)
          "--entry" => entries.push(value)
          "--depth" =>
            depth = match parse_natural(value) {
              Some(n) => n
              None => return Err("scan: --depth needs a number >= 0")
            }
          "--target" => target = value
          "--profile" =>
            profile = match value {
              "structural" => @scan.Profile::Structural
              "evidence" => @scan.Profile::Evidence
              _ => return Err("scan: unknown profile \{value}")
            }
          "--findings" =>
            findings = match value {
              "selected" => @scan.FindingScope::Selected
              "reachable" => @scan.FindingScope::Reachable
              _ => return Err("scan: unknown findings scope \{value}")
            }
          "--out" => out = Some(value)
          _ => return Err("scan: unknown option \{flag}")
        }
        i += 2
      }
      match module_root {
        Some(module_root) =>
          Ok(
            Scan(
              module_root~,
              packages~,
              files~,
              entries~,
              depth~,
              target~,
              profile~,
              findings~,
              out~,
            ),
          )
        None => Err("scan: --module is required")
      }
    }
    ["findings", .. rest] => {
      let mut db : String? = None
      let mut rule : String? = None
      let mut package_path : String? = None
      let mut file : String? = None
      let mut limit = 20
      let mut cursor : String? = None
      let mut max_output_bytes : Int32? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("findings: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--db" => db = Some(value)
          "--rule" => rule = Some(value)
          "--package" => package_path = Some(value)
          "--file" => file = Some(value)
          "--cursor" => cursor = Some(value)
          "--limit" =>
            limit = match parse_natural(value) {
              Some(n) if n > 0 && n <= 1000 => n
              _ => return Err("findings: --limit needs a number in 1..1000")
            }
          "--max-output-bytes" =>
            max_output_bytes = match parse_natural(value) {
              Some(n) if n > 0 => Some(n)
              _ => return Err("findings: --max-output-bytes needs a number > 0")
            }
          _ => return Err("findings: unknown option \{flag}")
        }
        i += 2
      }
      match db {
        Some(db) =>
          Ok(
            Findings(
              db~,
              rule~,
              package_path~,
              file~,
              limit~,
              cursor~,
              max_output_bytes~,
            ),
          )
        None => Err("findings: --db is required")
      }
    }
    ["inspect", .. rest] => {
      let mut db : String? = None
      let mut id : String? = None
      let mut view = "summary"
      let mut max_nodes = 80
      let mut max_output_bytes : Int32? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("inspect: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--db" => db = Some(value)
          "--id" => id = Some(value)
          "--view" => view = value
          "--max-nodes" =>
            max_nodes = match parse_natural(value) {
              Some(n) if n > 0 => n
              _ => return Err("inspect: --max-nodes needs a number > 0")
            }
          "--max-output-bytes" =>
            max_output_bytes = match parse_natural(value) {
              Some(n) if n > 0 => Some(n)
              _ => return Err("inspect: --max-output-bytes needs a number > 0")
            }
          _ => return Err("inspect: unknown option \{flag}")
        }
        i += 2
      }
      match (db, id) {
        (Some(db), Some(id)) =>
          Ok(Inspect(db~, id~, view~, max_nodes~, max_output_bytes~))
        (None, _) => Err("inspect: --db is required")
        (_, None) => Err("inspect: --id is required")
      }
    }
    ["validate", .. rest] => {
      let mut db : String? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("validate: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--db" => db = Some(value)
          _ => return Err("validate: unknown option \{flag}")
        }
        i += 2
      }
      match db {
        Some(db) => Ok(Validate(db~))
        None => Err("validate: --db is required")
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
