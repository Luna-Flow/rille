///|
fn format_name(format : Format) -> String {
  match format {
    Json => "json"
    Mermaid => "mermaid"
    Dot => "dot"
    Text => "text"
  }
}

///|
fn run_parse(dirs : Array[String]) -> Unit {
  let results = []
  for dir in dirs {
    for path in mbt_files_below(dir) {
      match read_text(path) {
        Some(text) => results.push((path, @syntax.diagnostics({ path, text, })))
        None => println("rille: cannot read \{path}")
      }
    }
  }
  println(parse_report(results))
}

///|
fn main {
  let args = @env.args()
  let rest = if args.length() > 0 { args[1:] } else { args[:] }
  match parse_args(rest) {
    Ok(Help) => println(usage)
    Ok(Graph(module_root~, package_path~, entry~, depth~, format~, target~)) =>
      println(
        "rille: graph is not implemented yet (module \{module_root}, package \{package_path}, entry \{entry}, depth \{depth}, format \{format_name(format)}, target \{target})",
      )
    Ok(Parse(dirs~)) => run_parse(dirs)
    Err(message) => println("rille: \{message}\n\{usage}")
  }
}
