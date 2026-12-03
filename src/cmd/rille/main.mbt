///|
/// `rille parse`: the report of the files below `dirs`; `SourceErrors` with
/// the report when a file has parser reports.
fn run_parse(dirs : Array[String]) -> String raise CliError {
  let results = []
  for dir in dirs {
    for path in mbt_files_below(dir) {
      guard read_text(path) is Some(text) else {
        raise Unreadable("cannot read \{path}")
      }
      results.push((path, @syntax.diagnostics({ path, text, })))
    }
  }
  let report = parse_report(results)
  if results.iter().any(r => r.1.length() > 0) {
    raise SourceErrors(report)
  }
  report
}

///|
/// `rille graph`: the rendering of the entry's graph.
fn run_graph(
  module_root : String,
  package_path : String,
  entry : String,
  depth : Int32,
  format : Format,
  target : String,
  cut : @render.Cut,
  fold : Bool,
  hide : Array[String],
) -> String raise CliError {
  let workspace = module_workspace(module_root, package_path, target)
  let full = if package_path == "" {
    workspace.module_name
  } else {
    workspace.module_name + "/" + package_path
  }
  let graph = @walk.draw(workspace, package_path=full, entry~, depth~) catch {
    @walk.DrawError::Entry(_, ..) as e => raise Entry("\{e}")
    ExternEntry(key) => raise Entry("\{key} is an extern stub")
    Build(e) => raise Internal("graph: \{e}")
  }
  let producer = producer(module_root)
  match format {
    Json => graph.document(producer).stringify(indent=2) + "\n"
    Mermaid => @render.mermaid(graph, producer~, cut~)
    Dot => @render.dot(graph, producer~, cut~)
    Text => @render.text_tree(graph, producer~, cut~)
    Tests => @render.test_list_view(graph, producer~, cut~, fold~, hide~)
  }
}

///|
/// One run of rille: the text to print, or why it failed.
fn run(args : ArrayView[String]) -> String raise CliError {
  match parse_args(args) {
    Ok(Help) => usage + "\n"
    Ok(Version) => version_text() + "\n"
    Ok(
      Graph(
        module_root~,
        package_path~,
        entry~,
        depth~,
        format~,
        target~,
        cut~,
        fold~,
        hide~,
      ),
    ) =>
      run_graph(
        module_root, package_path, entry, depth, format, target, cut, fold, hide,
      )
    Ok(Parse(dirs~)) => run_parse(dirs) + "\n"
    Ok(Inventory(module_root~, target~, packages~, format~)) =>
      run_inventory(module_root, target, packages, format)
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
    ) =>
      run_scan(
        module_root, packages, files, entries, declaration_ids, depth, target, profile,
        findings, out, format,
      )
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
    ) =>
      run_findings(
        db, rule, package_path, file, limit, limit_given, cursor, max_output_bytes,
        format, with_evidence, group_by,
      )
    Ok(Inspect(db~, ids~, view~, max_nodes~, max_output_bytes~)) =>
      run_inspect(db, ids, view, max_nodes, max_output_bytes)
    Ok(Validate(db~)) => run_validate(db)
    Ok(Obligations(db~, id~, kind~, site~, max_output_bytes~)) =>
      run_obligations(db, id, kind, site, max_output_bytes)
    Ok(Coverage(db~, status~, group_by~, limit~, cursor~, max_output_bytes~)) =>
      run_coverage(db, status, group_by, limit, cursor, max_output_bytes)
    Ok(Audit(module_root~, package_path~, entries~, depth~, target~)) =>
      run_audit(module_root, package_path, entries, depth, target)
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
    ) =>
      run_ledger(
        action,
        db,
        out,
        ledger,
        id,
        state,
        note,
        input,
        kind,
        limit,
        cursor,
        max_output_bytes,
        module_root~,
      )
    Err(message) => raise Usage("\{message}\n\{usage}")
  }
}

///|
fn main {
  let output = run(program_args(@env.args())) catch {
    SourceErrors(report) as e => {
      print_text(report)
      @env.exit(e.exit_status())
    }
    e => {
      println("rille: \{e.message()}")
      @env.exit(e.exit_status())
    }
  }
  print_text(output)
}

///|
/// Prints a text that ends with a newline without adding a second one.
fn print_text(text : String) -> Unit {
  if text.has_suffix("\n") {
    println(text.clamped_view(end=text.length() - 1))
  } else {
    println(text)
  }
}
