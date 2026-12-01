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
fn main {
  let args = @env.args()
  let rest = if args.length() > 0 { args[1:] } else { args[:] }
  match parse_args(rest) {
    Ok(Help) => println(usage)
    Ok(Graph(module_root~, package_path~, entry~, depth~, format~, target~)) =>
      println(
        "rille: graph is not implemented yet (module \{module_root}, package \{package_path}, entry \{entry}, depth \{depth}, format \{format_name(format)}, target \{target})",
      )
    Ok(Parse(dirs~)) =>
      println("rille: parse is not implemented yet (\{dirs.join(" ")})")
    Err(message) => println("rille: \{message}\n\{usage}")
  }
}
