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
/// directory, the requested target, every package and the inputs those
/// packages were built from.
#derive(Debug)
pub struct Repository {
  module_name : String
  source_dir : String
  target : String
  packages : Array[RepositoryPackage]
  inputs : SourceInputManifest
}

///|
/// A repository built from explicit fixtures. Its input manifest is derived
/// from the effective configuration of those fixtures and labelled
/// `synthetic`, so it never claims to be a digest of files on disk.
pub fn Repository::new(
  module_name~ : String,
  source_dir~ : String,
  target~ : String,
  packages~ : Array[RepositoryPackage],
) -> Repository {
  let packages = packages.copy()
  {
    module_name,
    source_dir,
    target,
    packages,
    inputs: synthetic_manifest(module_name, source_dir, target, packages),
  }
}

///|
/// A repository with the input manifest a caller actually read. The manifest
/// must describe this repository; a disagreement is an error, never a silent
/// repair.
pub fn Repository::with_inputs(
  module_name~ : String,
  source_dir~ : String,
  target~ : String,
  packages~ : Array[RepositoryPackage],
  inputs~ : SourceInputManifest,
) -> Repository raise InputIdentityError {
  if inputs.module_name() != module_name {
    raise ManifestMismatch(
      field="module_name",
      manifest=inputs.module_name(),
      repository=module_name,
    )
  }
  if inputs.source_dir() != source_dir {
    raise ManifestMismatch(
      field="source_dir",
      manifest=inputs.source_dir(),
      repository=source_dir,
    )
  }
  if inputs.target() != target {
    raise ManifestMismatch(
      field="target",
      manifest=inputs.target(),
      repository=target,
    )
  }
  { module_name, source_dir, target, packages: packages.copy(), inputs, }
}

///|
/// The inputs this repository was read from, as one immutable record.
pub fn Repository::inputs(self : Repository) -> SourceInputManifest {
  self.inputs
}

///|
/// The manifest of a fixture repository: the module's effective identity and
/// every package's effective imports and target selection. Fixtures carry no
/// file bytes for `moon.mod`/`moon.pkg`, so what is encoded is the parsed
/// configuration, and `origin` says `synthetic`.
fn synthetic_manifest(
  module_name : String,
  source_dir : String,
  target : String,
  packages : Array[RepositoryPackage],
) -> SourceInputManifest {
  let inputs : Array[InputRecord] = []
  let diagnostics : Array[String] = []
  inputs.push(
    InputRecord::new(
      relative_path="moon.mod",
      kind=ModuleConfig,
      state=Read(
        digest_text(
          identity_list("synthetic-module/v1", [
            identity_atom(module_name),
            identity_atom(source_dir),
          ]),
        ),
      ),
      target_condition=None,
      target_unknown=false,
    ),
  )
  let ordered = packages.copy()
  ordered.sort_by((a, b) => a.path.compare(b.path))
  for pkg in ordered {
    let config_path = package_dir(source_dir, pkg.path) + "moon.pkg"
    match pkg.config_error {
      Some(message) => {
        inputs.push(
          InputRecord::new(
            relative_path=config_path,
            kind=PackageConfig,
            state=Invalid(digest_text("synthetic-config-error/v1\n" + message)),
            target_condition=None,
            target_unknown=false,
          ),
        )
        diagnostics.push(config_path + ": " + message)
      }
      None =>
        inputs.push(
          InputRecord::new(
            relative_path=config_path,
            kind=PackageConfig,
            state=Read(synthetic_package_digest(pkg)),
            target_condition=None,
            target_unknown=false,
          ),
        )
    }
    for file in pkg.files {
      match file.read_error {
        Some(message) => diagnostics.push(file.path + ": " + message)
        None => ()
      }
      let state = match file.text {
        Some(text) => Read(digest_text(text))
        None => Unreadable
      }
      inputs.push(
        InputRecord::new(
          relative_path=file.path,
          kind=Source,
          state~,
          target_condition=file.target_condition,
          target_unknown=file.unknown_target,
        ),
      )
    }
  }
  manifest_unchecked(
    origin="synthetic",
    module_name~,
    source_dir~,
    target~,
    discovery_complete=true,
    inputs~,
    diagnostics~,
  )
}

///|
/// The effective configuration of a fixture package: its sorted imports and
/// its unknown-target file names. Nothing here is read from disk.
fn synthetic_package_digest(pkg : RepositoryPackage) -> String {
  let imports : Array[(String, String)] = []
  for pair in pkg.imports {
    imports.push(pair)
  }
  imports.sort_by((a, b) => a.0.compare(b.0))
  let unknown = pkg.unknown_targets.copy()
  unknown.sort()
  digest_text(
    identity_list("synthetic-package-config/v1", [
      identity_list(
        "imports",
        imports.map(pair => {
          identity_list("import/v1", [
            identity_atom(pair.0),
            identity_atom(pair.1),
          ])
        }),
      ),
      identity_list("unknown-targets", unknown.map(identity_atom)),
    ]),
  )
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
