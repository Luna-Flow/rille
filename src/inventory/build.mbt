// Building the inventory from a repository. Every discovered file gets a
// record, every selected file is parsed, and every parser report, unreadable
// file, broken package and unknown target condition is retained.

///|
fn diagnostic(
  kind : InventoryDiagnosticKind,
  package_path : String,
  file : String?,
  span : @source.Span?,
  message : String,
) -> InventoryDiagnostic {
  { kind, package_path, file, span, message, }
}

///|
/// The resolution name of a declaration: its package, the name a call uses
/// and the kind that decides precedence (inherent over trait impl). Two
/// declarations sharing this key are ambiguous to a resolver.
#derive(Eq, Hash)
priv struct ResolutionKey {
  package_path : String
  display_name : String
  kind : DeclarationKind
}

///|
fn declaration_of_function(
  package_path : String,
  file : String,
  def : @syntax.FunctionDef,
  target : String,
) -> Declaration {
  let (kind, owner) = match def.owner {
    Free => (Free, "")
    Inherent(t) => (Inherent, t.name)
    TraitImpl(t) => (TraitImpl, t.name)
  }
  let id : DeclarationId = {
    package_path,
    file,
    kind,
    owner,
    name: def.name,
    start_line: def.span.start_line,
    start_col: def.span.start_col,
  }
  let has_body = match def.body {
    Code(_) => true
    Extern => false
  }
  // The same three-valued decision the resolver indexes by
  // (`@syntax.TargetGate::holds`), so a declaration is an entry for a target
  // exactly when the resolver indexes it for that target.
  let raw = match def.target_gate {
    Always => ""
    When(_, raw~) => raw
    Unreadable(raw) => raw
  }
  let target : DeclarationTarget = match def.target_gate.holds(target) {
    Some(true) => Included
    Some(false) => Excluded(raw)
    None => Unknown(raw)
  }
  { id, span: def.span, has_body, target, }
}

///|
fn unreadable_message(file : RepositoryFile) -> String {
  let detail = match file.read_error {
    Some(reason) => ": " + reason
    None => ""
  }
  "cannot read " + file.path + detail
}

///|
fn package_status(
  selected : Array[InventoryFile],
  diagnostics : Array[InventoryDiagnostic],
) -> (CoverageStatus, Array[String]) {
  let reasons = []
  if selected.length() == 0 {
    return (Complete, reasons)
  }
  let mut unreadable = false
  for file in selected {
    if !file.readable {
      unreadable = true
      reasons.push("unreadable: \{file.path}")
    }
  }
  let mut parser = false
  for d in diagnostics {
    if d.kind is Parser {
      parser = true
    }
  }
  if unreadable && parser {
    (Partial, reasons)
  } else if unreadable {
    (Partial, reasons)
  } else if parser {
    reasons.push("parser diagnostics")
    (Partial, reasons)
  } else {
    (Complete, reasons)
  }
}

///|
/// Builds the inventory. `repository` is sorted first, so equal repositories
/// give equal inventories. Test files and target-excluded files are excluded
/// with a typed reason; a broken package is `Failed` and every one of its
/// files is excluded as `PackageConfigMissing`.
pub fn Inventory::build(repository : Repository) -> Inventory {
  let packages = repository.packages.copy()
  packages.sort_by((a, b) => a.path.compare(b.path))
  let package_records : Array[InventoryPackage] = []
  let all_files : Array[InventoryFile] = []
  let declarations : Array[Declaration] = []
  let seen_declarations : Map[ResolutionKey, Unit] = Map([])
  let diagnostics : Array[InventoryDiagnostic] = []
  let coverage : Array[CoverageRecord] = []
  for pkg in packages {
    let files = pkg.files.copy()
    files.sort_by((a, b) => a.path.compare(b.path))
    let package_files : Array[InventoryFile] = []
    let package_diagnostics : Array[InventoryDiagnostic] = []
    match pkg.config_error {
      Some(reason) => {
        package_diagnostics.push(
          diagnostic(
            MissingPackage,
            pkg.path,
            None,
            None,
            "package \{pkg.path}: \{reason}",
          ),
        )
        for file in files {
          package_files.push({
            path: file.path,
            package_path: pkg.path,
            target: target_state(file),
            selected: false,
            exclusion: Some(PackageConfigMissing),
            readable: file.text is Some(_),
            digest: match file.text {
              Some(text) => digest_text(text)
              None => "unreadable"
            },
            declarations: [],
          })
        }
      }
      None =>
        for file in files {
          let excluded : ExclusionReason? = if file_is_test(file.path) {
            Some(TestFile)
          } else if !file_included(pkg, file, repository.target) {
            Some(Target(repository.target))
          } else {
            None
          }
          let selected = excluded is None
          let readable = file.text is Some(_)
          let file_declarations : Array[DeclarationId] = []
          if selected {
            match file.text {
              None =>
                package_diagnostics.push(
                  diagnostic(
                    Unreadable,
                    pkg.path,
                    Some(file.path),
                    None,
                    unreadable_message(file),
                  ),
                )
              Some(text) => {
                let parsed = @syntax.parse({ path: file.path, text, })
                if file.unknown_target {
                  package_diagnostics.push(
                    diagnostic(
                      UnknownTarget,
                      pkg.path,
                      Some(file.path),
                      None,
                      "the target condition of \{file.path} is not understood; it is read for every target",
                    ),
                  )
                }
                for report in parsed.diagnostics {
                  package_diagnostics.push(
                    diagnostic(
                      Parser,
                      pkg.path,
                      Some(file.path),
                      Some(report.span),
                      report.message,
                    ),
                  )
                }
                for item in parsed.items {
                  match item {
                    Function(def) =>
                      if !file_is_test(file.path) {
                        let declaration = declaration_of_function(
                          pkg.path,
                          file.path,
                          def,
                          repository.target,
                        )
                        let key : ResolutionKey = {
                          package_path: declaration.id.package_path(),
                          display_name: declaration.id.display_name(),
                          kind: declaration.id.kind(),
                        }
                        if seen_declarations.contains(key) {
                          package_diagnostics.push(
                            diagnostic(
                              DuplicateDeclaration,
                              pkg.path,
                              Some(declaration.id.file),
                              Some(declaration.span),
                              "declaration " +
                              declaration.id.reference() +
                              " has the same resolution name as another declaration",
                            ),
                          )
                        } else {
                          seen_declarations[key] = ()
                        }
                        if declaration.target is Excluded(raw) {
                          package_diagnostics.push(
                            diagnostic(
                              TargetExcludedDeclaration,
                              pkg.path,
                              Some(declaration.id.file),
                              Some(declaration.span),
                              "declaration " +
                              declaration.id.reference() +
                              " is not built for target \{repository.target}: its \{raw} does not hold",
                            ),
                          )
                        }
                        file_declarations.push(declaration.id)
                        declarations.push(declaration)
                      }
                    _ => ()
                  }
                }
              }
            }
          }
          package_files.push({
            path: file.path,
            package_path: pkg.path,
            target: target_state(file),
            selected,
            exclusion: excluded,
            readable,
            digest: match file.text {
              Some(text) => digest_text(text)
              None => "unreadable"
            },
            declarations: file_declarations,
          })
        }
    }
    let selected_files = package_files.filter(f => f.selected)
    let (status, reasons) = match pkg.config_error {
      Some(reason) => (Failed, ["package configuration: " + reason])
      None => package_status(selected_files, package_diagnostics)
    }
    package_records.push({
      path: pkg.path,
      files: package_files,
      status,
      reasons,
    })
    for file in package_files {
      all_files.push(file)
    }
    for d in package_diagnostics {
      diagnostics.push(d)
    }
    coverage.push(
      CoverageRecord::new(
        scope_kind="package",
        scope_id=pkg.path,
        dimension="inventory",
        status~,
        reasons~,
      ),
    )
  }
  all_files.sort_by((a, b) => {
    let c = a.package_path.compare(b.package_path)
    if c != 0 {
      c
    } else {
      a.path.compare(b.path)
    }
  })
  declarations.sort_by((a, b) => compare_declaration_id(a.id, b.id))
  diagnostics.sort_by((a, b) => {
    let c = a.package_path.compare(b.package_path)
    if c != 0 {
      return c
    }
    let fa = a.file.unwrap_or("")
    let fb = b.file.unwrap_or("")
    let c = fa.compare(fb)
    if c != 0 {
      return c
    }
    let la = match a.span {
      Some(s) => s.start_line
      None => 0
    }
    let lb = match b.span {
      Some(s) => s.start_line
      None => 0
    }
    if la != lb {
      return la.compare(lb)
    }
    a.message.compare(b.message)
  })
  {
    module_name: repository.module_name,
    source_dir: repository.source_dir,
    target: repository.target,
    packages: package_records,
    files: all_files,
    declarations,
    diagnostics,
    coverage,
  }
}
