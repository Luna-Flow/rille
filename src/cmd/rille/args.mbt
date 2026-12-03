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
  /// `rille inventory --module <root> --target <target>
  /// [--format full|summary] [--package <path>...]`
  Inventory(
    module_root~ : String,
    target~ : String,
    packages~ : Array[String],
    format~ : String,
  )
  /// `rille scan --module <root> [--package <path>...] [--file <path>...]
  /// [--entry <name>...] [--depth N] [--target T] [--profile P]
  /// [--findings selected|reachable]`
  Scan(
    module_root~ : String,
    packages~ : Array[String],
    files~ : Array[String],
    entries~ : Array[String],
    declaration_ids~ : Array[String],
    depth~ : Int32,
    target~ : String,
    profile~ : @scan.Profile,
    findings~ : @scan.FindingScope,
    out~ : String?,
    format~ : String,
  )
  /// `rille findings --db <dir> [--rule R] [--package P] [--file F]
  /// [--limit N] [--cursor C] [--max-output-bytes B]
  /// [--format full|compact] [--with-evidence] [--group-by rule]`
  Findings(
    db~ : String,
    rule~ : String?,
    package_path~ : String?,
    file~ : String?,
    limit~ : Int32,
    limit_given~ : Bool,
    cursor~ : String?,
    max_output_bytes~ : Int32?,
    format~ : String,
    with_evidence~ : Bool,
    group_by~ : String?,
  )
  /// `rille inspect --db <dir> --id <candidate> [--id <candidate>...]
  /// [--view summary|evidence|graph] [--max-nodes N] [--max-output-bytes B]`
  Inspect(
    db~ : String,
    ids~ : Array[String],
    view~ : String,
    max_nodes~ : Int32,
    max_output_bytes~ : Int32?,
  )
  /// `rille obligations --db <dir> --id <candidate> --kind <kind>
  /// [--max-output-bytes B]`
  Obligations(
    db~ : String,
    id~ : String,
    kind~ : String,
    site~ : String?,
    max_output_bytes~ : Int32?,
  )
  /// `rille coverage --db <dir> [--status S] [--group-by D] [--limit N]
  /// [--cursor C] [--max-output-bytes B]`
  Coverage(
    db~ : String,
    status~ : String?,
    group_by~ : String?,
    limit~ : Int32,
    cursor~ : String?,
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
  /// `rille ledger <action> --db <dir> [--ledger <dir>] [--out <dir>]
  /// [--id <id>] [--state <state>] [--note <text>] [--input <file>]
  /// [--kind <kind>] [--limit N] [--cursor C] [--max-output-bytes B]`
  Ledger(
    action~ : String,
    db~ : String,
    out~ : String?,
    ledger~ : String?,
    id~ : String?,
    state~ : String?,
    note~ : String?,
    input~ : String?,
    kind~ : String?,
    limit~ : Int32,
    cursor~ : String?,
    max_output_bytes~ : Int32?,
    module_root~ : String?,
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
  #|  rille inventory --module <root> [--target T]
  #|                  [--format full|summary] [--package <path>...]
  #|  rille scan --module <root> [--package <path>...] [--file <path>...]
  #|             [--entry <name>...] [--declaration-id ID...]
  #|             [--depth N] [--target T]
  #|             [--profile structural|evidence]
  #|             [--findings selected|reachable] [--out <dir>]
  #|             [--format full|summary]
  #|  rille findings --db <dir> [--rule R] [--package P] [--file F]
  #|                  [--limit N] [--cursor C] [--max-output-bytes B]
  #|                  [--format full|compact] [--with-evidence]
  #|                  [--group-by rule]
  #|  rille validate --db <dir>
  #|  rille inspect --db <dir> --id <id> [--id <id>...]
  #|                [--view summary|evidence|graph]
  #|                [--max-nodes N] [--max-output-bytes B]
  #|  rille obligations --db <dir> --id <id> --kind <kind> [--site S]
  #|                    [--max-output-bytes B]
  #|  rille coverage --db <dir> [--status complete|partial|failed|not_run]
  #|                 [--group-by package|reason|declaration-kind|status]
  #|                 [--limit N] [--cursor C] [--max-output-bytes B]
  #|  rille ledger init --db <dir> --out <ledger>
  #|  rille ledger annotate --db <dir> --ledger <dir> --id <id>
  #|                        --state unexamined|investigating|deferred|examined
  #|                        [--note <text>]
  #|  rille ledger claim --db <dir> --ledger <dir> --input <file>
  #|  rille ledger record --db <dir> --ledger <dir> --input <file>
  #|  rille ledger decide --db <dir> --ledger <dir> --input <file>
  #|  rille ledger query --db <dir> --ledger <dir> [--state S] [--kind K]
  #|                     [--id I] [--limit N] [--cursor C]
  #|                     [--max-output-bytes B]
  #|  rille ledger validate --db <dir> --ledger <dir> [--module <root>]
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
  #|        one `rille.inventory/1` JSON document. `--format summary` prints
  #|        one bounded `rille.inventory-summary/1` object of counts for the
  #|        selected packages instead (`--package` needs this format).
  #|scan    run the structural rules over the selected entries. Package and
  #|        file selectors choose the reported scope; entry selectors refine
  #|        it. No selector means every eligible entry. Ambiguous selectors
  #|        are errors with their candidates. `--declaration-id` selects one
  #|        exact declaration by the `selector` that `inventory` and
  #|        `coverage` print (`rille.declaration/1:...`, bound to the source
  #|        snapshot and target; another snapshot or target is refused), or
  #|        by its canonical display text (`<reference> kind=fn`,
  #|        `kind=method` or `kind=impl`) when exactly one declaration prints
  #|        that text; there is no fuzzy fallback.
  #|        `--profile structural` keeps the v0.0.3 analysis; `--findings
  #|        selected` restricts reported findings without restricting
  #|        resolution. `--format summary` writes the same dataset and prints
  #|        one bounded `rille.scan-summary/1` object (it needs --out); its
  #|        `coverage` object accounts for every selected entry as complete,
  #|        partial, failed or not run against the selection the scan
  #|        recorded, and states `complete_claim`; a directory that could not
  #|        be listed is recorded, never treated as empty.
  #|validate
  #|        check every stored artifact of the dataset <dir> against the
  #|        manifest, recompute its identities and statistics, and exit
  #|        nonzero on any inconsistency. `findings` checks only metadata;
  #|        `inspect` checks the artifacts it reads.
  #|findings
  #|        query a stored dataset with bounded, deterministic results; the
  #|        cursor is tied to the dataset snapshot. Filters: --rule, --package,
  #|        --file. Default --limit 20. `--format compact` prints
  #|        `rille.findings/2`: one first site with its span, distinct site
  #|        and occurrence counts, unique packages and files, the evidence
  #|        count and a next_action, and reads no artifact. --with-evidence
  #|        adds a bounded evidence summary per listed candidate.
  #|        --group-by rule prints `rille.finding-groups/1` and takes no
  #|        cursor, no --limit and no evidence.
  #|inspect
  #|        read one candidate: summary, its evidence records, or a bounded
  #|        local graph excerpt (default --view summary, --max-nodes 80).
  #|        Repeat --id (up to 32) to read several: the result is one
  #|        `rille.inspect-batch/1` envelope in request order, --max-nodes is
  #|        the total node budget, and an unknown id fails the request.
  #|obligations
  #|        the rewrite plan of one candidate for one named rewrite: the
  #|        obligations that rewrite would have to prove, each judged only
  #|        by a validated record of the same candidate, snapshot, target,
  #|        model and typed subject; a matching proposition name alone is
  #|        not evidence, and a question the dataset never asked is
  #|        `missing`, not `unknown`.
  #|        A plan never certifies a transformation: it reports what is
  #|        proven, what is missing and what is refuted, and its
  #|        `transformation_correctness` stays unknown. Kinds, in order:
  #|        remove_repeated_condition, hoist_condition, merge_branches,
  #|        extract_function, fuse_loops, cache_value and
  #|        remove_unreachable_branch; decision density is a metric and
  #|        names no rewrite. `--site` names the exact site a plan about one
  #|        site needs. The earlier working-tree strings
  #|        merge_repeated_condition, merge_similar_branches and
  #|        merge_similar_loops are accepted as deprecated aliases, and the
  #|        plan reports the canonical kind.
  #|coverage
  #|        every stored entry's trace — declaration, `selector` for
  #|        `scan --declaration-id`, file, target, status, reasons and
  #|        per-stage coverage — paged by status, with a bounded summary of
  #|        the dataset's accounting: the selection it recorded, whether
  #|        discovery was complete, and `complete_claim` (complete_known_scope,
  #|        discovery_incomplete, partial or unknown). `--group-by` pages the
  #|        counts per package, reason, declaration kind or status instead
  #|        (`rille.coverage-groups/1`). Reads only the entry records.
  #|ledger  the investigation ledger next to a dataset: an append-only chain
  #|        of annotations, claims, evidence and decisions. `init` records the
  #|        dataset identity and never overwrites an existing ledger;
  #|        `claim`, `record` and `decide` read one JSON object from --input;
  #|        `query` pages candidates joined with their investigation state and
  #|        claims; `validate` replays the chain and checks every reference
  #|        and artifact digest. `unknown` is never promoted, and the dataset
  #|        is never written.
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
      let packages : Array[String] = []
      let mut format = "full"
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
          "--package" => packages.push(value)
          "--format" =>
            match value {
              "full" | "summary" => format = value
              _ => return Err("inventory: unknown format \{value}")
            }
          _ => return Err("inventory: unknown option \{flag}")
        }
        i += 2
      }
      if format == "full" && packages.length() > 0 {
        return Err(
          "inventory: --package needs --format summary; the full inventory has no scoped schema",
        )
      }
      match module_root {
        Some(module_root) =>
          Ok(Inventory(module_root~, target~, packages~, format~))
        None => Err("inventory: --module is required")
      }
    }
    ["scan", .. rest] => {
      let mut module_root : String? = None
      let packages : Array[String] = []
      let files : Array[String] = []
      let entries : Array[String] = []
      let declaration_ids : Array[String] = []
      let mut depth = 1
      let mut target = "native"
      let mut profile = @scan.Profile::Structural
      let mut findings = @scan.FindingScope::Selected
      let mut out : String? = None
      let mut format = "full"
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
          "--declaration-id" => declaration_ids.push(value)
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
          "--format" =>
            match value {
              "full" | "summary" => format = value
              _ => return Err("scan: unknown format \{value}")
            }
          _ => return Err("scan: unknown option \{flag}")
        }
        i += 2
      }
      if format == "summary" && out is None {
        return Err("scan: --format summary needs --out")
      }
      match module_root {
        Some(module_root) =>
          Ok(
            Scan(
              module_root~,
              packages~,
              files~,
              entries~,
              declaration_ids~,
              depth~,
              target~,
              profile~,
              findings~,
              out~,
              format~,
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
      let mut limit_given = false
      let mut format = "full"
      let mut with_evidence = false
      let mut group_by : String? = None
      let mut cursor : String? = None
      let mut max_output_bytes : Int32? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if flag == "--with-evidence" {
          with_evidence = true
          i += 1
          continue
        }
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
          "--format" =>
            match value {
              "full" | "compact" => format = value
              _ => return Err("findings: unknown format \{value}")
            }
          "--group-by" =>
            match value {
              "rule" => group_by = Some(value)
              _ => return Err("findings: unknown --group-by \{value}")
            }
          "--limit" => {
            limit_given = true
            limit = match parse_natural(value) {
              Some(n) if n > 0 && n <= 1000 => n
              _ => return Err("findings: --limit needs a number in 1..1000")
            }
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
      if with_evidence && format != "compact" {
        return Err("findings: --with-evidence needs --format compact")
      }
      if group_by is Some(_) {
        if with_evidence {
          return Err("findings: --group-by takes no evidence")
        }
        if cursor is Some(_) {
          return Err("findings: --group-by takes no cursor")
        }
        if limit_given {
          return Err("findings: --group-by takes no --limit")
        }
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
              limit_given~,
              cursor~,
              max_output_bytes~,
              format~,
              with_evidence~,
              group_by~,
            ),
          )
        None => Err("findings: --db is required")
      }
    }
    ["inspect", .. rest] => {
      let mut db : String? = None
      let ids : Array[String] = []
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
          "--id" => ids.push(value)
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
      if ids.length() == 0 {
        return Err("inspect: --id is required")
      }
      if ids.length() > 32 {
        return Err("inspect: at most 32 --id values per request")
      }
      let seen : Map[String, Unit] = Map([])
      for id in ids {
        if seen.contains(id) {
          return Err("inspect: duplicate --id \{id}")
        }
        seen[id] = ()
      }
      match db {
        Some(db) => Ok(Inspect(db~, ids~, view~, max_nodes~, max_output_bytes~))
        None => Err("inspect: --db is required")
      }
    }
    ["obligations", .. rest] => {
      let mut db : String? = None
      let mut id : String? = None
      let mut kind : String? = None
      let mut site : String? = None
      let mut max_output_bytes : Int32? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("obligations: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--db" => db = Some(value)
          // One candidate and one rewrite per plan: a repeated selector would
          // be a silent choice, so it is refused.
          "--id" => {
            if id is Some(_) {
              return Err("obligations: --id is given more than once")
            }
            id = Some(value)
          }
          "--kind" => {
            if kind is Some(_) {
              return Err("obligations: --kind is given more than once")
            }
            kind = Some(value)
          }
          "--site" => {
            if site is Some(_) {
              return Err("obligations: --site is given more than once")
            }
            site = Some(value)
          }
          "--max-output-bytes" =>
            max_output_bytes = match parse_natural(value) {
              Some(n) if n > 0 => Some(n)
              _ =>
                return Err("obligations: --max-output-bytes needs a number > 0")
            }
          _ => return Err("obligations: unknown option \{flag}")
        }
        i += 2
      }
      match (db, id, kind) {
        (Some(db), Some(id), Some(kind)) =>
          Ok(Obligations(db~, id~, kind~, site~, max_output_bytes~))
        (None, _, _) => Err("obligations: --db is required")
        (_, None, _) => Err("obligations: --id is required")
        _ => Err("obligations: --kind is required")
      }
    }
    ["coverage", .. rest] => {
      let mut db : String? = None
      let mut status : String? = None
      let mut group_by : String? = None
      let mut limit = 20
      let mut cursor : String? = None
      let mut max_output_bytes : Int32? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("coverage: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--db" => db = Some(value)
          "--status" => {
            if status is Some(_) {
              return Err("coverage: --status is given more than once")
            }
            if !@dataset.coverage_entry_statuses.contains(value) {
              return Err(
                "coverage: unknown --status \{value}; expected " +
                @dataset.coverage_entry_statuses.join(", "),
              )
            }
            status = Some(value)
          }
          "--group-by" => {
            if group_by is Some(_) {
              return Err("coverage: --group-by is given more than once")
            }
            if !@dataset.coverage_group_dimensions.contains(value) {
              return Err(
                "coverage: unknown --group-by \{value}; expected " +
                @dataset.coverage_group_dimensions.join(", "),
              )
            }
            group_by = Some(value)
          }
          "--limit" =>
            limit = match parse_natural(value) {
              Some(n) if n > 0 => n
              _ => return Err("coverage: --limit needs a number > 0")
            }
          "--cursor" => cursor = Some(value)
          "--max-output-bytes" =>
            max_output_bytes = match parse_natural(value) {
              Some(n) if n > 0 => Some(n)
              _ => return Err("coverage: --max-output-bytes needs a number > 0")
            }
          _ => return Err("coverage: unknown option \{flag}")
        }
        i += 2
      }
      match db {
        Some(db) =>
          Ok(
            Coverage(
              db~,
              status~,
              group_by~,
              limit~,
              cursor~,
              max_output_bytes~,
            ),
          )
        None => Err("coverage: --db is required")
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
    ["ledger", action, .. rest] => {
      match action {
        "init"
        | "annotate"
        | "claim"
        | "record"
        | "decide"
        | "query"
        | "validate" => ()
        other => return Err("ledger: unknown action \{other}")
      }
      let mut db : String? = None
      let mut out : String? = None
      let mut ledger : String? = None
      let mut id : String? = None
      let mut state : String? = None
      let mut note : String? = None
      let mut input : String? = None
      let mut kind : String? = None
      let mut limit = 20
      let mut cursor : String? = None
      let mut max_output_bytes : Int32? = None
      let mut module_root : String? = None
      let mut i = 0
      while i < rest.length() {
        let flag = rest[i]
        if i + 1 >= rest.length() {
          return Err("ledger: \{flag} needs a value")
        }
        let value = rest[i + 1]
        match flag {
          "--db" => db = Some(value)
          "--out" => out = Some(value)
          "--ledger" => ledger = Some(value)
          "--id" => id = Some(value)
          "--state" => state = Some(value)
          "--note" => note = Some(value)
          "--input" => input = Some(value)
          "--kind" => kind = Some(value)
          // Only `validate` reads source text, to check reference bounds.
          "--module" =>
            if action == "validate" {
              module_root = Some(value)
            } else {
              return Err("ledger: --module applies only to `ledger validate`")
            }
          "--cursor" => cursor = Some(value)
          "--limit" =>
            limit = match parse_natural(value) {
              Some(n) if n > 0 && n <= 1000 => n
              _ => return Err("ledger: --limit needs a number in 1..1000")
            }
          "--max-output-bytes" =>
            max_output_bytes = match parse_natural(value) {
              Some(n) if n > 0 => Some(n)
              _ => return Err("ledger: --max-output-bytes needs a number > 0")
            }
          _ => return Err("ledger: unknown option \{flag}")
        }
        i += 2
      }
      match db {
        Some(db) =>
          Ok(
            Ledger(
              action~,
              db~,
              out~,
              ledger~,
              id~,
              state~,
              note~,
              input~,
              kind~,
              limit~,
              cursor~,
              max_output_bytes~,
              module_root~,
            ),
          )
        None => Err("ledger: --db is required")
      }
    }
    [other, ..] => Err("unknown command \{other}")
  }
}
