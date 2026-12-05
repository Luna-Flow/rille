// File-system access: the only IO of rille besides printing.

///|
/// Every `.mbt` file below `dir`, sorted by path; `Unreadable` when `dir` or
/// a directory below it cannot be read.
fn mbt_files_below(dir : String) -> Array[String] raise CliError {
  let out = []
  collect_mbt_files(dir, out)
  out.sort()
  out
}

///|
fn collect_mbt_files(dir : String, out : Array[String]) -> Unit raise CliError {
  let entries = @fs.read_dir(dir) catch {
    _ => raise Unreadable("cannot read the directory \{dir}")
  }
  for name in entries {
    let path = dir + "/" + name
    let is_dir = @fs.is_dir(path) catch { _ => false }
    if is_dir {
      collect_mbt_files(path, out)
    } else if name.has_suffix(".mbt") {
      out.push(path)
    }
  }
}

///|
fn read_text(path : String) -> String? {
  Some(@fs.read_file_to_string(path)) catch {
    _ => None
  }
}

///|
/// The text of the file at `path`, or whether it is missing or reading it
/// was denied. A denial is told by the message of the error (`Permission
/// denied`, `Operation not permitted`), which is what the file system and
/// moonrun's sandbox give; any other error counts as missing.
fn read_file(path : String) -> FileRead {
  Text(@fs.read_file_to_string(path)) catch {
    IOError(message) =>
      if message.contains("Permission denied") ||
        message.contains("Operation not permitted") {
        Denied
      } else {
        Missing
      }
  }
}

///|
/// The file-system calls package discovery makes, injected so that a failure
/// of each one can be tested. Every call returns its error instead of
/// swallowing it; the production adapter is `disk_discovery_io`.
priv struct DiscoveryIo {
  /// The names in a directory.
  list : (String) -> Result[Array[String], String]
  /// Whether a path is a directory.
  is_dir : (String) -> Result[Bool, String]
  /// The text of a file and, when it cannot be read, the reason.
  read : (String) -> (String?, String?)
}

///|
fn disk_discovery_io() -> DiscoveryIo {
  {
    list: dir => {
      Ok(@fs.read_dir(dir).to_owned()) catch {
        IOError(message) => Err(message)
      }
    },
    is_dir: path => {
      Ok(@fs.is_dir(path)) catch {
        IOError(message) => Err(message)
      }
    },
    read: read_file_detail,
  }
}

///|
/// The `.mbt` files directly in `dir` (not below), sorted by name, or the
/// reason the directory could not be listed. A caller decides what an
/// unlisted package means; it is never an empty package.
fn mbt_files_in(dir : String) -> Result[Array[String], String] {
  let entries = @fs.read_dir(dir) catch {
    IOError(message) => return Err(message)
  }
  let out = []
  for name in entries {
    if name.has_suffix(".mbt") {
      out.push(name)
    }
  }
  out.sort()
  Ok(out)
}

///|
/// The workspace of the module at `root`: a package is read from disk the
/// first time the resolver asks for it, and files are named relative to
/// `root`. The module's `moon.mod` and the `moon.pkg` of the entry's package
/// `package_path` are read first, so that a missing or denied file
/// (`Unreadable`) and a broken one (`Invalid`) are told apart. A package
/// other than the entry's that cannot be read later stays out of the graph:
/// calls into it are unresolved (`outside_module`).
fn module_workspace(
  root : String,
  package_path : String,
  target : String,
) -> @resolve.Workspace raise CliError {
  let policy_note = "(under moonrun or moonx, the policy must allow reading the module)"
  guard read_text(root + "/moon.mod") is Some(moon_mod) else {
    raise Unreadable("cannot read \{root}/moon.mod \{policy_note}")
  }
  let info = @config.module_info(moon_mod) catch {
    e => raise Invalid("\{root}/moon.mod: \{e}")
  }
  let name = info.name
  let source_prefix = if info.source_dir == "" {
    ""
  } else {
    info.source_dir + "/"
  }
  let dir_of = (rel : String) => {
    if rel == "" {
      source_prefix
    } else {
      source_prefix + rel + "/"
    }
  }
  let entry_pkg = root + "/" + dir_of(package_path) + "moon.pkg"
  guard read_text(entry_pkg) is Some(entry_moon_pkg) else {
    raise Unreadable("cannot read \{entry_pkg} \{policy_note}")
  }
  ignore(
    @config.package_config(entry_moon_pkg) catch {
      e => raise Invalid("\{entry_pkg}: \{e}")
    },
  )
  let load = (path : String) => {
    let rel = if path == name {
      ""
    } else if path.has_prefix(name + "/") {
      path.clamped_view(start=name.length() + 1).to_owned()
    } else {
      return None
    }
    let shown_dir = dir_of(rel)
    let dir = root + "/" + shown_dir
    guard read_text(dir + "moon.pkg") is Some(moon_pkg) else { return None }
    let config = @config.package_config(moon_pkg) catch { _ => return None }
    let files = []
    // A package directory that cannot be listed is not loaded: calls into it
    // stay unresolved instead of resolving against an empty package.
    guard mbt_files_in(dir) is Ok(names) else { return None }
    for file in names {
      if @config.is_code_file(file) && config.includes(file, target) {
        match read_text(dir + file) {
          Some(text) =>
            files.push(@source.SourceFile::{ path: shown_dir + file, text, })
          None => ()
        }
      }
    }
    let unknown_target_files = config.unknown_targets.map(file => {
      shown_dir + file
    })
    Some(@resolve.PackageSource::{
      path,
      files,
      imports: config.imports,
      unknown_target_files,
    })
  }
  { module_name: name, target, load, }
}

///|
/// The text of a file and, when it cannot be read, the reason.
fn read_file_detail(path : String) -> (String?, String?) {
  (Some(@fs.read_file_to_string(path)), None) catch {
    IOError(message) => (None, Some(message))
  }
}

///|
/// Whether a directory name is one rille does not descend into when it
/// discovers packages.
fn skipped_directory(name : String) -> Bool {
  name == "_build" ||
  name == "target" ||
  name == "node_modules" ||
  (name.length() > 0 && name.get_char(0) is Some('.'))
}

///|
/// One directory discovery listed: its module-relative package identity, its
/// path on disk, and the plain files it holds (from the same listing).
priv struct DiscoveredDir {
  rel : String
  dir : String
  files : Array[String]
}

///|
/// Every directory below `dir`, visited once in sorted name order, with the
/// files of its one listing. Intended exclusions (`skipped_directory`) are
/// not visited. A directory that cannot be listed, or an entry that cannot be
/// classified, is recorded in `failures` with its module-relative path and
/// is not visited: the directories found so far stay, and nothing below the
/// failure is presented as known. Only the source root raises.
fn discover_package_dirs(
  io : DiscoveryIo,
  dir : String,
  rel : String,
  shown_prefix : String,
  out : Array[DiscoveredDir],
  failures : Array[@inventory.DiscoveryFailure],
) -> Unit raise CliError {
  let at_root = rel == ""
  let shown = (name : String) => {
    if at_root {
      shown_prefix + name
    } else {
      shown_prefix + rel + "/" + name
    }
  }
  let entries = match (io.list)(dir) {
    Ok(entries) => entries.copy()
    Err(message) => {
      if at_root {
        raise Unreadable("cannot read the directory \{dir}: \{message}")
      }
      let path = if shown_prefix == "" && at_root {
        "."
      } else {
        shown_prefix + rel
      }
      failures.push(
        @inventory.DiscoveryFailure::new(
          path~,
          code="list_directory_failed",
          message~,
        ),
      )
      return
    }
  }
  entries.sort()
  let files : Array[String] = []
  let children : Array[(String, String)] = []
  for name in entries {
    if skipped_directory(name) {
      continue
    }
    let path = if dir.has_suffix("/") { dir + name } else { dir + "/" + name }
    match (io.is_dir)(path) {
      Ok(true) => {
        let child = if rel == "" { name } else { rel + "/" + name }
        children.push((path, child))
      }
      Ok(false) => files.push(name)
      Err(message) =>
        failures.push(
          @inventory.DiscoveryFailure::new(
            path=shown(name),
            code="classify_entry_failed",
            message~,
          ),
        )
    }
  }
  out.push({ rel, dir, files, })
  for child in children {
    discover_package_dirs(io, child.0, child.1, shown_prefix, out, failures)
  }
}

///|
/// Reads a module into the inventory's pure repository. Every discovered
/// file keeps its read error; a package whose `moon.pkg` cannot be read or
/// parsed keeps that reason, so the inventory can count it as failed rather
/// than omit it.
fn repository_from_disk(
  root : String,
  target : String,
  io~ : DiscoveryIo = disk_discovery_io(),
) -> @inventory.Repository raise CliError {
  let policy_note = "(under moonrun or moonx, the policy must allow reading the module)"
  let moon_mod = match (io.read)(root + "/moon.mod") {
    (Some(text), _) => text
    (None, _) => raise Unreadable("cannot read \{root}/moon.mod \{policy_note}")
  }
  let info = @config.module_info(moon_mod) catch {
    e => raise Invalid("\{root}/moon.mod: \{e}")
  }
  // Every input is digested here, from the bytes just read, and never read a
  // second time. Read errors are diagnostics; they are not part of identity.
  let inputs : Array[@inventory.InputRecord] = []
  let input_diagnostics : Array[String] = []
  inputs.push(
    @inventory.InputRecord::new(
      relative_path="moon.mod",
      kind=@inventory.InputKind::ModuleConfig,
      state=@inventory.InputState::Read(@inventory.digest_text(moon_mod)),
      target_condition=None,
      target_unknown=false,
    ),
  )
  let at_module_root = info.source_dir == ""
  let source_prefix = if at_module_root { "" } else { info.source_dir + "/" }
  let source_root = if at_module_root {
    root
  } else {
    root + "/" + info.source_dir
  }
  let dirs : Array[DiscoveredDir] = []
  let failures : Array[@inventory.DiscoveryFailure] = []
  discover_package_dirs(io, source_root, "", source_prefix, dirs, failures)
  dirs.sort_by((a, b) => a.rel.compare(b.rel))
  for failure in failures {
    input_diagnostics.push(
      "discovery: \{failure.code()} at \{failure.path()}: \{failure.message()}",
    )
  }
  let packages : Array[@inventory.RepositoryPackage] = []
  for discovered in dirs {
    let rel = discovered.rel
    let dir = discovered.dir
    let shown_dir = if rel == "" {
      source_prefix
    } else {
      source_prefix + rel + "/"
    }
    let moon_pkg_path = dir + "/moon.pkg"
    let file_names = discovered.files.filter(name => name.has_suffix(".mbt"))
    let has_package = discovered.files.contains("moon.pkg")
    if !has_package && file_names.length() == 0 {
      continue
    }
    let (imports, targets, unknown_targets, config_error) = if !has_package {
      inputs.push(
        @inventory.InputRecord::new(
          relative_path=shown_dir + "moon.pkg",
          kind=@inventory.InputKind::PackageConfig,
          state=@inventory.InputState::Missing,
          target_condition=None,
          target_unknown=false,
        ),
      )
      input_diagnostics.push("no moon.pkg in " + dir)
      (Map([]), Map([]), [], Some("no moon.pkg in " + dir))
    } else {
      match (io.read)(moon_pkg_path) {
        (Some(text), _) => {
          let digest = @inventory.digest_text(text)
          let outcome = try @config.package_config(text) catch {
            e => Err("\{e}")
          } noraise {
            config => Ok(config)
          }
          match outcome {
            Ok(config) => {
              inputs.push(
                @inventory.InputRecord::new(
                  relative_path=shown_dir + "moon.pkg",
                  kind=@inventory.InputKind::PackageConfig,
                  state=@inventory.InputState::Read(digest),
                  target_condition=None,
                  target_unknown=false,
                ),
              )
              (config.imports, config.targets, config.unknown_targets, None)
            }
            Err(message) => {
              inputs.push(
                @inventory.InputRecord::new(
                  relative_path=shown_dir + "moon.pkg",
                  kind=@inventory.InputKind::PackageConfig,
                  state=@inventory.InputState::Invalid(digest),
                  target_condition=None,
                  target_unknown=false,
                ),
              )
              input_diagnostics.push("\{moon_pkg_path}: \{message}")
              (Map([]), Map([]), [], Some(message))
            }
          }
        }
        (None, reason) => {
          inputs.push(
            @inventory.InputRecord::new(
              relative_path=shown_dir + "moon.pkg",
              kind=@inventory.InputKind::PackageConfig,
              state=@inventory.InputState::Unreadable,
              target_condition=None,
              target_unknown=false,
            ),
          )
          input_diagnostics.push(
            "cannot read \{moon_pkg_path}: " + reason.unwrap_or("unreadable"),
          )
          (
            Map([]),
            Map([]),
            [],
            Some(
              "cannot read \{moon_pkg_path}: " + reason.unwrap_or("unreadable"),
            ),
          )
        }
      }
    }
    let files : Array[@inventory.RepositoryFile] = []
    for name in file_names {
      let path = shown_dir + name
      let (text, read_error) = (io.read)(dir + "/" + name)
      match read_error {
        Some(message) => input_diagnostics.push(path + ": " + message)
        None => ()
      }
      let state = match text {
        Some(content) =>
          @inventory.InputState::Read(@inventory.digest_text(content))
        None => @inventory.InputState::Unreadable
      }
      inputs.push(
        @inventory.InputRecord::new(
          relative_path=path,
          kind=@inventory.InputKind::Source,
          state~,
          target_condition=targets.get(name),
          target_unknown=unknown_targets.contains(name),
        ),
      )
      files.push(
        @inventory.RepositoryFile::new(
          path~,
          text~,
          read_error~,
          target_condition=targets.get(name),
          unknown_target=unknown_targets.contains(name),
        ),
      )
    }
    packages.push(
      @inventory.RepositoryPackage::new(
        path=rel,
        imports~,
        config_error~,
        files~,
        unknown_targets~,
      ),
    )
  }
  let manifest = @inventory.SourceInputManifest::new(
    origin="disk",
    module_name=info.name,
    source_dir=info.source_dir,
    target~,
    discovery_complete=failures.length() == 0,
    inputs~,
    diagnostics=input_diagnostics,
    discovery_failures=failures,
  ) catch {
    e => raise Invalid("\{e}")
  }
  @inventory.Repository::with_inputs(
    module_name=info.name,
    source_dir=info.source_dir,
    target~,
    packages~,
    inputs=manifest,
  ) catch {
    e => raise Invalid("\{e}")
  }
}
