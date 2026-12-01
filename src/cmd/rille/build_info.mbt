// The version of rille. The commit it was built from is in
// `build_commit.mbt`.

///|
/// The version of rille: the `version` of its `moon.mod` (a test checks
/// that they are equal, so a release that bumps one must bump the other).
let rille_version : String = "0.0.1"

///|
/// The producer of a graph drawn from the module at `module_root`.
fn producer(module_root : String) -> @graph.Producer {
  {
    name: "rille",
    version: rille_version,
    commit: build_commit_info(),
    module_commit: module_commit(module_root),
  }
}

///|
fn build_commit_info() -> @graph.Commit {
  match build_commit {
    Some(hash) => Known(hash)
    None => Unknown(reason="not embedded: built from a source checkout")
  }
}

///|
/// The line `rille --version` prints.
fn version_text() -> String {
  let commit = match build_commit_info() {
    Known(hash) => "commit \{hash}"
    Unknown(reason~) => "commit unknown: \{reason}"
  }
  "rille \{rille_version} (\{commit})"
}
