// File-system access: the only IO of rille besides printing.

///|
/// Every `.mbt` file below `dir`, sorted by path.
fn mbt_files_below(dir : String) -> Array[String] {
  let out = []
  collect_mbt_files(dir, out)
  out.sort()
  out
}

///|
fn collect_mbt_files(dir : String, out : Array[String]) -> Unit {
  let entries = @fs.read_dir(dir) catch { _ => return }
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
/// first time the resolver asks for it. Files are named relative to `root`.
/// Fails with a message when `moon.mod` cannot be read or has no name.
fn module_workspace(
  root : String,
  target : String,
) -> Result[@resolve.Workspace, String] {
  guard read_text(root + "/moon.mod") is Some(moon_mod) else {
    return Err(
      "cannot read \{root}/moon.mod (under moonrun or moonx, the policy must allow reading the module)",
    )
  }
  let info = @config.module_info(moon_mod) catch { e => return Err("\{e}") }
  let name = info.name
  let source_prefix = if info.source_dir == "" {
    ""
  } else {
    info.source_dir + "/"
  }
  let load = (path : String) => {
    let rel = if path == name {
      ""
    } else if path.has_prefix(name + "/") {
      path.clamped_view(start=name.length() + 1).to_owned()
    } else {
      return None
    }
    let shown_dir = if rel == "" {
      source_prefix
    } else {
      source_prefix + rel + "/"
    }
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
  Ok({ module_name: name, load, })
}
