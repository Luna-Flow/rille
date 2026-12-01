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
