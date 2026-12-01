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
