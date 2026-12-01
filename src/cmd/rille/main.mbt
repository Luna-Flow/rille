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
fn run_graph(
  module_root : String,
  package_path : String,
  entry : String,
  depth : Int32,
  format : Format,
  target : String,
) -> Unit {
  let workspace = match module_workspace(module_root, target) {
    Ok(workspace) => workspace
    Err(message) => {
      println("rille: \{message}")
      return
    }
  }
  let full = if package_path == "" {
    workspace.module_name
  } else {
    workspace.module_name + "/" + package_path
  }
  let graph = @walk.draw(workspace, package_path=full, entry~, depth~) catch {
    e => {
      println("rille: \{e}")
      return
    }
  }
  match format {
    Json => println(graph.to_json().stringify(indent=2))
    Mermaid => print_text(@render.mermaid(graph))
    Dot => print_text(@render.dot(graph))
    Text => print_text(@render.text_tree(graph))
    Tests => print_text(@render.test_list(graph))
  }
}

///|
fn main {
  match parse_args(program_args(@env.args())) {
    Ok(Help) => println(usage)
    Ok(Graph(module_root~, package_path~, entry~, depth~, format~, target~)) =>
      run_graph(module_root, package_path, entry, depth, format, target)
    Ok(Parse(dirs~)) => run_parse(dirs)
    Err(message) => println("rille: \{message}\n\{usage}")
  }
}

///|
/// Prints a rendering, which ends with a newline, without a second one.
fn print_text(text : String) -> Unit {
  if text.has_suffix("\n") {
    println(text.clamped_view(end=text.length() - 1))
  } else {
    println(text)
  }
}
