// Selectors: package and file selectors contribute the selected scopes;
// entry selectors refine them. No selector means every eligible entry. An
// ambiguous selector is an error with its candidates, never a silent choice.

///|
/// A selector could not be resolved.
pub suberror SelectorError {
  /// A path is not a normalized module-relative path.
  InvalidPath(path~ : String, reason~ : String)
  /// The package is not in the inventory.
  UnknownPackage(package_path~ : String, candidates~ : Array[String])
  /// The file is not a discovered source file.
  UnknownFile(path~ : String, candidates~ : Array[String])
  /// The file exists but the inventory excluded it (a test file or a
  /// target-excluded file).
  ExcludedFile(path~ : String, reason~ : String)
  /// No declaration in the selected scope matches the entry.
  UnknownEntry(entry~ : String, candidates~ : Array[String])
  /// More than one declaration in the selected scope matches the entry.
  AmbiguousEntry(entry~ : String, candidates~ : Array[String])
}

///|
pub impl Show for SelectorError with fn output(self, logger) {
  let list = (candidates : Array[String]) => {
    if candidates.length() == 0 {
      ""
    } else {
      "; candidates: " + candidates.join(", ")
    }
  }
  match self {
    InvalidPath(path~, reason~) =>
      logger.write_string("invalid path `\{path}`: \{reason}")
    UnknownPackage(package_path~, candidates~) =>
      logger.write_string(
        "unknown package `\{package_path}`" + list(candidates),
      )
    UnknownFile(path~, candidates~) =>
      logger.write_string("unknown file `\{path}`" + list(candidates))
    ExcludedFile(path~, reason~) =>
      logger.write_string("file `\{path}` is excluded: \{reason}")
    UnknownEntry(entry~, candidates~) =>
      logger.write_string(
        "no declaration `\{entry}` in scope" + list(candidates),
      )
    AmbiguousEntry(entry~, candidates~) =>
      logger.write_string(
        "ambiguous entry `\{entry}`: " + candidates.join(", "),
      )
  }
}

///|
/// The selectors a scan was asked for. Each array is repeatable; an empty
/// array is "not given".
#derive(Debug)
pub struct Selection {
  packages : Array[String]
  files : Array[String]
  entries : Array[String]
  /// Exact declaration identities, from a framed `--declaration-id`.
  declarations : Array[DeclarationId]
  /// `DeclarationId::canonical` display texts, from a legacy
  /// `--declaration-id`. Each is compared, as text, with every declaration of
  /// the inventory; two declarations with the same text are ambiguous.
  declaration_texts : Array[String]
}

///|
pub fn Selection::new(
  packages~ : Array[String],
  files~ : Array[String],
  entries~ : Array[String],
  declarations~ : Array[DeclarationId] = [],
  declaration_texts~ : Array[String] = [],
) -> Selection {
  {
    packages: packages.copy(),
    files: files.copy(),
    entries: entries.copy(),
    declarations: declarations.copy(),
    declaration_texts: declaration_texts.copy(),
  }
}

///|
pub fn Selection::none() -> Selection {
  {
    packages: [],
    files: [],
    entries: [],
    declarations: [],
    declaration_texts: [],
  }
}

///|
pub fn Selection::packages(self : Selection) -> Iter[String] {
  self.packages.iter()
}

///|
pub fn Selection::files(self : Selection) -> Iter[String] {
  self.files.iter()
}

///|
pub fn Selection::entries(self : Selection) -> Iter[String] {
  self.entries.iter()
}

///|
/// The resolved selected scope: the packages and files whose source is
/// reported, and the entries to scan. Resolution still uses the whole
/// module; this scope only restricts reporting and entry enumeration.
#derive(Debug)
pub struct SelectedScope {
  packages : Array[String]
  files : Array[String]
  entries : Array[Declaration]
}

///|
pub fn SelectedScope::packages(self : SelectedScope) -> Iter[String] {
  self.packages.iter()
}

///|
pub fn SelectedScope::files(self : SelectedScope) -> Iter[String] {
  self.files.iter()
}

///|
pub fn SelectedScope::entries(self : SelectedScope) -> Iter[Declaration] {
  self.entries.iter()
}

///|
pub fn SelectedScope::contains_file(
  self : SelectedScope,
  path : String,
) -> Bool {
  self.files.contains(path)
}

///|
pub fn SelectedScope::contains_package(
  self : SelectedScope,
  package_path : String,
) -> Bool {
  self.packages.contains(package_path)
}

///|
fn unique_sorted(values : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for value in values {
    if !out.contains(value) {
      out.push(value)
    }
  }
  out.sort()
  out
}

///|
fn near_paths(path : String, candidates : Array[String]) -> Array[String] {
  let base = match path.rev_find("/") {
    Some(i) => path.clamped_view(start=i + 1).to_owned()
    None => path
  }
  let out = candidates.filter(c => {
    let name = match c.rev_find("/") {
      Some(i) => c.clamped_view(start=i + 1).to_owned()
      None => c
    }
    name == base
  })
  out.sort()
  out
}

///|
fn package_files(inventory : Inventory, package_path : String) -> Array[String] {
  let out = []
  for file in inventory.files {
    if file.package_path == package_path && file.selected {
      out.push(file.path)
    }
  }
  out.sort()
  out
}

///|
/// Whether a declaration is in one of the selected files of the scope. The
/// declaration's package is implied by its file and is checked too.
fn declaration_in_files(
  declaration : Declaration,
  files : Array[String],
) -> Bool {
  files.contains(declaration.id.file)
}

///|
/// Resolves selectors against the inventory. Every ambiguous or unknown
/// selector raises with its candidates; nothing is chosen silently.
pub fn Inventory::select(
  self : Inventory,
  selection : Selection,
) -> SelectedScope raise SelectorError {
  // Normalize and validate package selectors.
  let selected_packages : Array[String] = []
  let all_packages = self.packages.map(p => p.path)
  for raw in selection.packages {
    let path = match normalize_package_path(raw) {
      Ok(path) => path
      Err(reason) => raise InvalidPath(path=raw, reason~)
    }
    if !all_packages.contains(path) {
      raise UnknownPackage(
        package_path=path,
        candidates=near_paths(path, all_packages),
      )
    }
    selected_packages.push(path)
  }
  // Normalize and validate file selectors.
  let selected_file_names : Array[String] = []
  let all_file_paths = self.files.map(f => f.path)
  for raw in selection.files {
    let path = match normalize_source_path(raw) {
      Ok(path) => path
      Err(reason) => raise InvalidPath(path=raw, reason~)
    }
    let found = self.files.filter(f => f.path == path)
    match found {
      [] =>
        raise UnknownFile(path~, candidates=near_paths(path, all_file_paths))
      [file, ..] =>
        if !file.selected {
          raise ExcludedFile(
            path~,
            reason=match file.exclusion {
              Some(reason) => reason.text()
              None => "not selected"
            },
          )
        }
    }
    selected_file_names.push(path)
  }
  // The selected files: package selectors contribute every selected file of
  // the package; file selectors contribute themselves. No selector means
  // every selected file.
  let scope_files : Array[String] = []
  if selected_packages.length() == 0 && selected_file_names.length() == 0 {
    for file in self.files {
      if file.selected {
        scope_files.push(file.path)
      }
    }
  } else {
    for package_path in selected_packages {
      for path in package_files(self, package_path) {
        scope_files.push(path)
      }
    }
    for path in selected_file_names {
      scope_files.push(path)
    }
  }
  let scope_files = unique_sorted(scope_files)
  let scope_packages : Array[String] = []
  for file in self.files {
    if file.selected &&
      scope_files.contains(file.path) &&
      !scope_packages.contains(file.package_path) {
      scope_packages.push(file.package_path)
    }
  }
  scope_packages.sort()
  // Candidate declarations in scope.
  let candidates = self.declarations.filter(d => {
    declaration_in_files(d, scope_files)
  })
  let entries : Array[Declaration] = []
  // A legacy display text becomes an exact identity only when exactly one
  // declaration of the whole module prints it.
  let exact_ids = selection.declarations.copy()
  for text in selection.declaration_texts {
    let printed = self.declarations.filter(d => d.id.canonical() == text)
    match printed {
      [declaration] => exact_ids.push(declaration.id)
      [] => raise UnknownEntry(entry=text, candidates=[])
      _ =>
        raise AmbiguousEntry(
          entry=text,
          candidates=printed.map(d => {
            "package `\{d.id.package_path}`, file `\{d.id.file}`, \{d.id.kind.name()} `\{d.id.display_name()}` at \{d.id.start_line}:\{d.id.start_col} (use its `selector`)"
          }),
        )
    }
  }
  if selection.entries.length() == 0 && exact_ids.length() == 0 {
    for declaration in candidates {
      if declaration.is_entry() {
        entries.push(declaration)
      }
    }
  } else {
    for entry in selection.entries {
      let matches = candidates.filter(d => {
        if entry.contains("::") {
          d.id.display_name() == entry
        } else {
          d.id.owner == "" && d.id.name == entry
        }
      })
      match matches {
        [declaration] => entries.push(declaration)
        [] => {
          // Suggest declarations anywhere in the module that carry the name,
          // so a user can add the right --package or --file.
          let suggestions = self.declarations.filter(d => {
            if entry.contains("::") {
              d.id.display_name() == entry
            } else {
              d.id.name == entry
            }
          })
          let refs = suggestions.map(d => d.id.reference())
          raise UnknownEntry(entry~, candidates=refs)
        }
        _ =>
          raise AmbiguousEntry(
            entry~,
            candidates=matches.map(d => d.id.reference()),
          )
      }
    }
    // Exact declaration identities: no fuzzy fallback and no display-name
    // matching. The identity must be in the selected scope, so a wrong
    // --package or --file cannot silently widen the scan.
    for id in exact_ids {
      let matches = candidates.filter(d => d.id == id)
      match matches {
        [declaration] =>
          if !declaration.has_body {
            raise ExcludedFile(
              path=id.file,
              reason="the declaration has no MoonBit body (extern stub)",
            )
          } else if declaration.target is Excluded(raw) {
            raise ExcludedFile(
              path=id.file,
              reason="the declaration's \{raw} does not hold for this target",
            )
          } else {
            entries.push(declaration)
          }
        [] => {
          let anywhere = self.declarations.filter(d => d.id == id)
          let refs = match anywhere {
            [declaration] => [declaration.id.canonical()]
            _ => []
          }
          raise UnknownEntry(entry=id.canonical(), candidates=refs)
        }
        _ =>
          raise AmbiguousEntry(
            entry=id.canonical(),
            candidates=matches.map(d => d.id.canonical()),
          )
      }
    }
  }
  let seen : Array[DeclarationId] = []
  let unique_entries : Array[Declaration] = []
  for declaration in entries {
    if !seen.contains(declaration.id) {
      seen.push(declaration.id)
      unique_entries.push(declaration)
    }
  }
  unique_entries.sort_by((a, b) => compare_declaration_id(a.id, b.id))
  { packages: scope_packages, files: scope_files, entries: unique_entries, }
}

///|
/// Whether an exact declaration is one of the selected entries.
pub fn SelectedScope::contains_declaration(
  self : SelectedScope,
  id : DeclarationId,
) -> Bool {
  self.entries.iter().any(declaration => declaration.id() == id)
}
