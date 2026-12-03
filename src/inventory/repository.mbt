// The pure input to the inventory: what the executable read from disk.
// Nothing here touches the file system; a caller may build a repository
// from disk, from a test fixture, or from a cached snapshot.

///|
/// One discovered source file, before target and test selection.
#derive(Debug)
pub struct RepositoryFile {
  path : String
  text : String?
  /// Why the file could not be read, when it could not.
  read_error : String?
  /// The file's `options(targets: ...)` condition, when it has one.
  target_condition : @config.TargetCondition?
  /// True when the condition has a form rille does not understand; the
  /// file is then selected for every target and marked target-unknown.
  unknown_target : Bool
}

///|
pub fn RepositoryFile::new(
  path~ : String,
  text~ : String?,
  read_error~ : String?,
  target_condition~ : @config.TargetCondition?,
  unknown_target~ : Bool,
) -> RepositoryFile {
  { path, text, read_error, target_condition, unknown_target, }
}

///|
/// One package discovered from `moon.pkg`.
#derive(Debug)
pub struct RepositoryPackage {
  path : String
  imports : Map[String, String]
  /// Why `moon.pkg` could not be read or parsed, when it could not.
  config_error : String?
  files : Array[RepositoryFile]
  /// The file names (package-relative) whose target condition is unknown,
  /// as `@config.PackageConfig::unknown_targets` reports them.
  unknown_targets : Array[String]
}

///|
pub fn RepositoryPackage::new(
  path~ : String,
  imports~ : Map[String, String],
  config_error~ : String?,
  files~ : Array[RepositoryFile],
  unknown_targets~ : Array[String],
) -> RepositoryPackage {
  {
    path,
    imports,
    config_error,
    files,
    unknown_targets: unknown_targets.copy(),
  }
}

///|
/// A module as discovered from disk: its identity, its declared source
/// directory, the requested target and every package.
#derive(Debug)
pub struct Repository {
  module_name : String
  source_dir : String
  target : String
  packages : Array[RepositoryPackage]
}

///|
pub fn Repository::new(
  module_name~ : String,
  source_dir~ : String,
  target~ : String,
  packages~ : Array[RepositoryPackage],
) -> Repository {
  { module_name, source_dir, target, packages: packages.copy(), }
}

///|
pub fn Repository::module_name(self : Repository) -> String {
  self.module_name
}

///|
pub fn Repository::target(self : Repository) -> String {
  self.target
}

///|
/// The full package path used by `resolve::Workspace`: the module name for
/// the root package, otherwise `module/package`.
pub fn Repository::full_package_path(
  self : Repository,
  package_path : String,
) -> String {
  if package_path == "" {
    self.module_name
  } else {
    self.module_name + "/" + package_path
  }
}

///|
/// The module-relative package identity of a full package path, or `None`
/// when it is outside this module.
pub fn Repository::relative_package_path(
  self : Repository,
  full_path : String,
) -> String? {
  if full_path == self.module_name {
    Some("")
  } else if full_path.has_prefix(self.module_name + "/") {
    Some(full_path.clamped_view(start=self.module_name.length() + 1).to_owned())
  } else {
    None
  }
}

///|
/// Finds a package by its module-relative identity.
pub fn Repository::find_package(
  self : Repository,
  package_path : String,
) -> RepositoryPackage? {
  for pkg in self.packages {
    if pkg.path == package_path {
      return Some(pkg)
    }
  }
  None
}

///|
fn target_state(file : RepositoryFile) -> @graph.TargetChoice {
  if file.unknown_target {
    Unknown(file=file.path)
  } else {
    Known
  }
}

///|
fn file_is_test(path : String) -> Bool {
  path.has_suffix("_test.mbt") || path.has_suffix("_wbtest.mbt")
}

///|
fn file_included(
  pkg : RepositoryPackage,
  file : RepositoryFile,
  target : String,
) -> Bool {
  if pkg.config_error is Some(_) {
    return false
  }
  if file_is_test(file.path) {
    return false
  }
  match file.target_condition {
    Some(condition) => condition.holds(target)
    None => true
  }
}

///|
/// The source files the resolver reads for this repository and target.
/// Unreadable files are absent from the resolver's view but stay in the
/// inventory, so the loss is visible.
pub fn RepositoryPackage::resolver_files(
  self : RepositoryPackage,
  target : String,
) -> Array[@source.SourceFile] {
  let out = []
  if self.config_error is Some(_) {
    return out
  }
  for file in self.files {
    if file_is_test(file.path) || !file_included(self, file, target) {
      continue
    }
    match file.text {
      Some(text) => out.push({ path: file.path, text, })
      None => ()
    }
  }
  out.sort_by((a, b) => a.path.compare(b.path))
  out
}

///|
/// A pure workspace over this repository. Every lookup is answered from the
/// cached text; a package outside the module or one whose configuration is
/// broken is `None`.
pub fn Repository::workspace(self : Repository) -> @resolve.Workspace {
  let load = (full_path : String) => {
    match self.relative_package_path(full_path) {
      None => None
      Some(relative) =>
        match self.find_package(relative) {
          None => None
          Some(pkg) =>
            match pkg.config_error {
              Some(_) => None
              None =>
                Some(@resolve.PackageSource::{
                  path: full_path,
                  files: pkg.resolver_files(self.target),
                  imports: pkg.imports,
                  unknown_target_files: pkg.unknown_targets.map(name => {
                    package_file_path(self.source_dir, pkg.path, name)
                  }),
                })
            }
        }
    }
  }
  { module_name: self.module_name, target: self.target, load, }
}

///|
fn package_dir(source_dir : String, package_path : String) -> String {
  let prefix = if source_dir == "" { "" } else { source_dir + "/" }
  if package_path == "" {
    prefix
  } else {
    prefix + package_path + "/"
  }
}

///|
fn package_file_path(
  source_dir : String,
  package_path : String,
  name : String,
) -> String {
  package_dir(source_dir, package_path) + name
}
