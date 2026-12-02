// Self-analysis driver: draws and audits every entry of every package of this
// module and writes the baseline artifacts under research/self-analysis/001/.
// It reads the whole tree and writes files, so it is skipped in normal runs;
// run it explicitly with `moon test --include-skipped` (or the `-i` index).

///|
/// The module root to analyze, from `RILLE_SELF_ANALYSIS_ROOT` (default `.`).
fn self_analysis_root() -> String {
  @env.get_env_var("RILLE_SELF_ANALYSIS_ROOT").unwrap_or(".")
}

///|
/// The output directory, from `RILLE_SELF_ANALYSIS_OUT` (default
/// `research/self-analysis/001`), created level by level.
fn self_analysis_out() -> String {
  let path = @env.get_env_var("RILLE_SELF_ANALYSIS_OUT").unwrap_or(
    "research/self-analysis/001",
  )
  let absolute = path.has_prefix("/")
  let mut prefix = if absolute { "/" } else { "" }
  for part in path.split("/") {
    if part == "" {
      continue
    }
    prefix = if prefix == "/" {
      "/\{part}"
    } else if prefix == "" {
      part.to_owned()
    } else {
      "\{prefix}/\{part}"
    }
    @fs.create_dir(prefix) catch {
      _ => ()
    }
  }
  path
}

///|
/// Every directory below `dir` that holds a `moon.pkg`, in depth-first order.
fn package_dirs_below(dir : String, out : Array[String]) -> Unit {
  let entries = @fs.read_dir(dir) catch { _ => return }
  for name in entries {
    let path = dir + "/" + name
    let is_dir = @fs.is_dir(path) catch { _ => false }
    if is_dir {
      if @fs.path_exists(path + "/moon.pkg") {
        out.push(path)
      }
      package_dirs_below(path, out)
    }
  }
}

///|
/// The entry name a definition is drawn as: `name`, or `Type::name`.
fn entry_name(def : @syntax.FunctionDef) -> String {
  match def.owner {
    Free => def.name
    Inherent(t) | TraitImpl(t) => "\{t.name}::\{def.name}"
  }
}

///|
/// The package path (relative to the source directory) of a directory below
/// `src`.
fn package_path_of(dir : String, root : String) -> String {
  let prefix = root + "/src/"
  if dir.has_prefix(prefix) {
    dir.clamped_view(start=prefix.length()).to_owned()
  } else {
    dir
  }
}

///|
/// Every entry of the package `pkg`, from the files the workspace's loader
/// chose for its target.
fn package_entries(
  workspace : @resolve.Workspace,
  pkg : String,
) -> Array[@audit.BatchEntry] {
  let full = workspace.module_name + "/" + pkg
  let source = match (workspace.load)(full) {
    Some(s) => s
    None => return []
  }
  let out = []
  for file in source.files {
    for item in @syntax.parse(file).items {
      if item is Function(def) {
        out.push(
          @audit.BatchEntry::new(
            package_path=pkg,
            entry=entry_name(def),
            depth=1,
          ),
        )
      }
    }
  }
  out
}

///|
/// The rule status as the document prints it.
fn status_name(status : @audit.RuleStatus) -> String {
  match status {
    Complete => "complete"
    Partial => "partial"
    Skipped => "skipped"
  }
}

///|
/// Self-analysis baseline: draws and audits every entry of every package of
/// this module, then writes baseline.json, findings.jsonl and benchmarks.json.
#skip("self-analysis baseline: writes research/ artifacts and reads the tree")
test "self-analysis baseline over every package entry" {
  let out_dir = self_analysis_out()
  let root = self_analysis_root()
  let target = "native"
  let workspace = module_workspace(root, "graph", target) catch {
    e => fail("workspace: \{e.message()}")
  }
  let dirs : Array[String] = []
  package_dirs_below(root + "/src", dirs)
  dirs.sort()
  let entries : Array[@audit.BatchEntry] = []
  for dir in dirs {
    entries.append(package_entries(workspace, package_path_of(dir, root)))
  }
  let rules = audit_rules() catch { e => fail("rules: \{e}") }
  let batch = run_audit_batch(
    workspace,
    entries,
    rules,
    producer(root),
    source_provenance(root),
  )

  @fs.write_string_to_file(
    out_dir + "/baseline.json",
    batch.to_json().stringify(indent=2) + "\n",
  ) catch {
    _ => fail("write baseline.json failed")
  }

  let lines = StringBuilder()
  let by_rule : Map[String, Int32] = Map([])
  let mut entries_ok = 0
  let mut entries_failed = 0
  let mut findings_total = 0
  for entry in batch.entries() {
    match entry.outcome {
      Run(subject, report) => {
        entries_ok += 1
        let graph = subject.graph()
        for execution in report.reports() {
          let r = execution.report()
          let status = status_name(r.status())
          for finding in r.findings() {
            findings_total += 1
            let rule_id = execution.id()
            by_rule[rule_id] = by_rule.get(rule_id).unwrap_or(0) + 1
            let m : Map[String, Json] = Map([])
            m["package"] = Json::string(entry.entry.package_path)
            m["entry"] = Json::string(entry.entry.entry)
            m["depth"] = Json::number(entry.entry.depth.to_double())
            m["rule"] = Json::string(rule_id)
            m["rule_version"] = Json::string(execution.version())
            m["status"] = Json::string(status)
            m["summary"] = Json::string(finding.summary())
            m["evidence"] = Json::string(finding.evidence())
            m["sites"] = Json::array(
              finding.sites().map(s => Json::string(s.to_string())).collect(),
            )
            m["occurrences"] = Json::array(
              finding
              .occurrences()
              .map(id => {
                let om : Map[String, Json] = Map([])
                om["id"] = Json::string(id.to_string())
                match graph.node(id) {
                  Some(node) => {
                    om["file"] = Json::string(node.span.file)
                    om["line"] = Json::number(node.span.start_line.to_double())
                  }
                  None => ()
                }
                Json::object(om)
              })
              .collect(),
            )
            lines.write_string(Json::object(m).stringify())
            lines.write_char('\n')
          }
        }
      }
      Failed(_) => entries_failed += 1
    }
  }
  @fs.write_string_to_file(out_dir + "/findings.jsonl", lines.to_string()) catch {
    _ => fail("write findings.jsonl failed")
  }

  let bm : Map[String, Json] = Map([])
  bm["schema"] = Json::string("rille.self-analysis/benchmarks/1")
  bm["packages"] = Json::number(dirs.length().to_double())
  bm["entries_total"] = Json::number(entries.length().to_double())
  bm["entries_ok"] = Json::number(entries_ok.to_double())
  bm["entries_failed"] = Json::number(entries_failed.to_double())
  bm["findings_total"] = Json::number(findings_total.to_double())
  let rules_m : Map[String, Json] = Map([])
  for id, count in by_rule {
    rules_m[id] = Json::number(count.to_double())
  }
  bm["findings_by_rule"] = Json::object(rules_m)
  @fs.write_string_to_file(
    out_dir + "/benchmarks.json",
    Json::object(bm).stringify(indent=2) + "\n",
  ) catch {
    _ => fail("write benchmarks.json failed")
  }

  println(
    "self-analysis: \{entries.length()} entries in \{dirs.length()} packages, \{findings_total} findings",
  )
}
