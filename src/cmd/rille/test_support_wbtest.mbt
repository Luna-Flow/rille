// Helpers shared by the command tests.

///|
/// Removes `path` and everything under it, ignoring what is already gone.
fn test_remove_tree(path : String) -> Unit {
  if !@fs.path_exists(path) {
    return
  }
  let is_dir = @fs.is_dir(path) catch { _ => return }
  if is_dir {
    let entries = @fs.read_dir(path) catch { _ => return }
    for name in entries {
      test_remove_tree(path + "/" + name)
    }
    @fs.remove_dir(path) catch {
      _ => ()
    }
  } else {
    @fs.remove_file(path) catch {
      _ => ()
    }
  }
}
