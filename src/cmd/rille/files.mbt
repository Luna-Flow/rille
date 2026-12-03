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
/// The `.mbt` files directly in `dir` (not below), sorted by name.
fn mbt_files_in(dir : String) -> Array[String] {
  let out = []
  let entries = @fs.read_dir(dir) catch { _ => return out }
  for name in entries {
    if name.has_suffix(".mbt") {
      out.push(name)
    }
  }
  out.sort()
  out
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
    for file in mbt_files_in(dir) {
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
/// Every directory below `dir` that has a `moon.pkg`, with its
/// module-relative package identity (empty for the source root).
fn discover_package_dirs(
  dir : String,
  rel : String,
  out : Array[(String, String)],
) -> Unit raise CliError {
  let entries = @fs.read_dir(dir) catch {
    _ => raise Unreadable("cannot read the directory \{dir}")
  }
  out.push((rel, dir))
  for name in entries {
    if skipped_directory(name) {
      continue
    }
    let path = if dir.has_suffix("/") { dir + name } else { dir + "/" + name }
    let is_dir = @fs.is_dir(path) catch { _ => false }
    if is_dir {
      let child = if rel == "" { name } else { rel + "/" + name }
      discover_package_dirs(path, child, out)
    }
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
) -> @inventory.Repository raise CliError {
  let policy_note = "(under moonrun or moonx, the policy must allow reading the module)"
  let moon_mod = match read_text(root + "/moon.mod") {
    Some(text) => text
    None => raise Unreadable("cannot read \{root}/moon.mod \{policy_note}")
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
  let source_prefix = if info.source_dir == "" {
    ""
  } else {
    info.source_dir + "/"
  }
  let source_root = if info.source_dir == "" {
    root
  } else {
    root + "/" + info.source_dir
  }
  let dirs : Array[(String, String)] = []
  discover_package_dirs(source_root, "", dirs)
  dirs.sort_by((a, b) => a.0.compare(b.0))
  let packages : Array[@inventory.RepositoryPackage] = []
  for pair in dirs {
    let (rel, dir) = pair
    let shown_dir = if rel == "" {
      source_prefix
    } else {
      source_prefix + rel + "/"
    }
    let moon_pkg_path = dir + "/moon.pkg"
    let file_names = mbt_files_in(dir)
    let has_package = @fs.path_exists(moon_pkg_path)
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
      match read_file_detail(moon_pkg_path) {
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
      let (text, read_error) = read_file_detail(dir + "/" + name)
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
    discovery_complete=true,
    inputs~,
    diagnostics=input_diagnostics,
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
