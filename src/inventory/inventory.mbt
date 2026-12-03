// A target-aware inventory of a module: every package, every source file,
// every declaration, and every reason a file or package was not selected.
//
// The inventory is pure: the executable reads the module and hands it a
// `Repository`. Paths here are module-root-relative source paths and
// package paths are module-relative package identities (the empty string is
// the package at the module's source root). Display names are derived; the
// identity of a declaration is structural.

///|
/// How a declaration is defined. This is part of its identity, so a free
/// function `f` and a method `T::f` are never the same declaration.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum DeclarationKind {
  Free
  Inherent
  TraitImpl
}

///|
pub fn DeclarationKind::name(self : DeclarationKind) -> String {
  match self {
    Free => "fn"
    Inherent => "method"
    TraitImpl => "impl"
  }
}

///|
/// The identity of a declaration: where it is written, what kind it is, its
/// owner (empty for a free function) and its source name. Two declarations
/// with the same display name in different packages or files are different
/// identities.
#derive(Eq, Hash, Compare, Debug)
pub struct DeclarationId {
  package_path : String
  file : String
  kind : DeclarationKind
  owner : String
  name : String
  start_line : Int32
  start_col : Int32
}

///|
pub fn DeclarationId::new(
  package_path~ : String,
  file~ : String,
  kind~ : DeclarationKind,
  owner~ : String,
  name~ : String,
  start_line~ : Int32,
  start_col~ : Int32,
) -> DeclarationId {
  { package_path, file, kind, owner, name, start_line, start_col, }
}

///|
/// `name` or `Type::name`: the name a user writes, never the identity.
pub fn DeclarationId::display_name(self : DeclarationId) -> String {
  if self.owner == "" {
    self.name
  } else {
    self.owner + "::" + self.name
  }
}

///|
/// A stable, human-readable reference used in messages. It is not parsed
/// back into an identity.
pub fn DeclarationId::reference(self : DeclarationId) -> String {
  let pkg = if self.package_path == "" { "<root>" } else { self.package_path }
  "\{pkg}:\{self.file}:\{self.start_line}:\{self.start_col} \{self.display_name()}"
}

///|
/// A declaration found by the inventory.
#derive(Debug)
pub struct Declaration {
  id : DeclarationId
  span : @source.Span
  /// True for a function with a MoonBit body (`extern` stubs have none and
  /// are not eligible entries).
  has_body : Bool
}

///|
pub fn Declaration::id(self : Declaration) -> DeclarationId {
  self.id
}

///|
pub fn Declaration::span(self : Declaration) -> @source.Span {
  self.span
}

///|
pub fn Declaration::has_body(self : Declaration) -> Bool {
  self.has_body
}

///|
/// Why a file is not part of the inventory. Every excluded file still has a
/// record, so `discovered = selected + excluded` is checkable.
#derive(Eq, Debug)
pub(all) enum ExclusionReason {
  /// A `_test.mbt` or `_wbtest.mbt` file. Test files are not enumerated in
  /// v0.0.4; they are recorded as explicitly excluded.
  TestFile
  /// The file's target condition does not hold for the requested target.
  Target(String)
  /// The package's `moon.pkg` is missing or does not parse, so no file of
  /// the package can be selected.
  PackageConfigMissing
}

///|
pub fn ExclusionReason::text(self : ExclusionReason) -> String {
  match self {
    TestFile => "test_file"
    Target(target) => "target:\{target}"
    PackageConfigMissing => "package_config_missing"
  }
}

///|
/// A discovered source file and the inventory's decision about it.
#derive(Debug)
pub struct InventoryFile {
  path : String
  package_path : String
  target : @graph.TargetChoice
  selected : Bool
  exclusion : ExclusionReason?
  readable : Bool
  /// A stable digest of the file text (or `unreadable`). Part of the source
  /// snapshot identity used by the analysis dataset.
  digest : String
  declarations : Array[DeclarationId]
}

///|
pub fn InventoryFile::path(self : InventoryFile) -> String {
  self.path
}

///|
pub fn InventoryFile::package_path(self : InventoryFile) -> String {
  self.package_path
}

///|
pub fn InventoryFile::selected(self : InventoryFile) -> Bool {
  self.selected
}

///|
pub fn InventoryFile::readable(self : InventoryFile) -> Bool {
  self.readable
}

///|
pub fn InventoryFile::target(self : InventoryFile) -> @graph.TargetChoice {
  self.target
}

///|
pub fn InventoryFile::declarations(self : InventoryFile) -> Iter[DeclarationId] {
  self.declarations.iter()
}

///|
/// The kind of an inventory diagnostic. Parser reports, unreadable files,
/// missing packages and unknown target conditions are all retained; none is
/// converted into silence.
#derive(Eq, Debug)
pub(all) enum InventoryDiagnosticKind {
  Parser
  Unreadable
  MissingPackage
  UnknownTarget
  DuplicateDeclaration
}

///|
pub fn InventoryDiagnosticKind::text(self : InventoryDiagnosticKind) -> String {
  match self {
    Parser => "parser"
    Unreadable => "unreadable"
    MissingPackage => "missing_package"
    UnknownTarget => "unknown_target"
    DuplicateDeclaration => "duplicate_declaration"
  }
}

///|
/// One retained problem of the inventory.
#derive(Debug)
pub struct InventoryDiagnostic {
  kind : InventoryDiagnosticKind
  package_path : String
  file : String?
  span : @source.Span?
  message : String
}

///|
pub fn InventoryDiagnostic::kind(
  self : InventoryDiagnostic,
) -> InventoryDiagnosticKind {
  self.kind
}

///|
pub fn InventoryDiagnostic::message(self : InventoryDiagnostic) -> String {
  self.message
}

///|
/// The state of one package in the inventory.
#derive(Eq, Debug)
pub(all) enum CoverageStatus {
  Complete
  Partial
  Failed
  NotRun
}

///|
pub fn CoverageStatus::text(self : CoverageStatus) -> String {
  match self {
    Complete => "complete"
    Partial => "partial"
    Failed => "failed"
    NotRun => "not_run"
  }
}

///|
/// A typed coverage record. Every accounting counter is derived from these
/// records, never maintained by hand.
#derive(Debug)
pub struct CoverageRecord {
  scope_kind : String
  scope_id : String
  status : CoverageStatus
  reasons : Array[String]
}

///|
pub fn CoverageRecord::new(
  scope_kind~ : String,
  scope_id~ : String,
  status~ : CoverageStatus,
  reasons~ : Array[String],
) -> CoverageRecord {
  { scope_kind, scope_id, status, reasons: reasons.copy(), }
}

///|
/// The counters an agent needs without writing a counting script.
#derive(Eq, Debug)
pub struct Accounting {
  discovered : Int32
  selected : Int32
  excluded : Int32
  requested : Int32
  complete : Int32
  partial : Int32
  failed : Int32
  not_run : Int32
}

///|
pub fn Accounting::file_counts(
  files : Array[InventoryFile],
) -> (Int32, Int32, Int32) {
  let mut selected = 0
  for file in files {
    if file.selected {
      selected += 1
    }
  }
  (files.length(), selected, files.length() - selected)
}

///|
/// Derives every counter from file records and coverage records.
pub fn Accounting::new(
  files : Array[InventoryFile],
  coverage : Array[CoverageRecord],
) -> Accounting {
  let (discovered, selected, excluded) = Accounting::file_counts(files)
  let mut complete = 0
  let mut partial = 0
  let mut failed = 0
  let mut not_run = 0
  for record in coverage {
    match record.status {
      Complete => complete += 1
      Partial => partial += 1
      Failed => failed += 1
      NotRun => not_run += 1
    }
  }
  {
    discovered,
    selected,
    excluded,
    requested: coverage.length(),
    complete,
    partial,
    failed,
    not_run,
  }
}

///|
/// The accounting invariants that must hold. An empty array means the
/// counters are consistent.
pub fn Accounting::violations(self : Accounting) -> Array[String] {
  let out = []
  if self.discovered != self.selected + self.excluded {
    out.push(
      "discovered (\{self.discovered}) != selected (\{self.selected}) + excluded (\{self.excluded})",
    )
  }
  if self.requested != self.complete + self.partial + self.failed + self.not_run {
    out.push(
      "requested (\{self.requested}) != complete + partial + failed + not_run",
    )
  }
  if self.selected < 0 || self.excluded < 0 || self.requested < 0 {
    out.push("a counter is negative")
  }
  out
}

///|
/// A package's inventory: its identity, its files in path order, and its
/// coverage status.
#derive(Debug)
pub struct InventoryPackage {
  path : String
  files : Array[InventoryFile]
  status : CoverageStatus
  reasons : Array[String]
}

///|
pub fn InventoryPackage::path(self : InventoryPackage) -> String {
  self.path
}

///|
pub fn InventoryPackage::files(self : InventoryPackage) -> Iter[InventoryFile] {
  self.files.iter()
}

///|
pub fn InventoryPackage::status(self : InventoryPackage) -> CoverageStatus {
  self.status
}

///|
/// The complete inventory of one module and target.
#derive(Debug)
pub struct Inventory {
  module_name : String
  source_dir : String
  target : String
  packages : Array[InventoryPackage]
  files : Array[InventoryFile]
  declarations : Array[Declaration]
  diagnostics : Array[InventoryDiagnostic]
  coverage : Array[CoverageRecord]
}

///|
pub fn Inventory::module_name(self : Inventory) -> String {
  self.module_name
}

///|
pub fn Inventory::source_dir(self : Inventory) -> String {
  self.source_dir
}

///|
pub fn Inventory::target(self : Inventory) -> String {
  self.target
}

///|
pub fn Inventory::packages(self : Inventory) -> Iter[InventoryPackage] {
  self.packages.iter()
}

///|
pub fn Inventory::files(self : Inventory) -> Iter[InventoryFile] {
  self.files.iter()
}

///|
pub fn Inventory::declarations(self : Inventory) -> Iter[Declaration] {
  self.declarations.iter()
}

///|
pub fn Inventory::diagnostics(self : Inventory) -> Iter[InventoryDiagnostic] {
  self.diagnostics.iter()
}

///|
pub fn Inventory::coverage(self : Inventory) -> Iter[CoverageRecord] {
  self.coverage.iter()
}

///|
pub fn Inventory::accounting(self : Inventory) -> Accounting {
  Accounting::new(self.files, self.coverage)
}

///|
/// Every declaration that can be an entry: a function or method with a body.
pub fn Inventory::entries(self : Inventory) -> Array[Declaration] {
  self.declarations.filter(d => d.has_body)
}

///|
/// The packages whose files are selected scope. A package with no selected
/// file is not in the result.
pub fn Inventory::selected_packages(self : Inventory) -> Array[String] {
  let out : Array[String] = []
  for pkg in self.packages {
    if pkg.files.iter().any(f => f.selected) {
      out.push(pkg.path)
    }
  }
  out.sort()
  out
}

///|
/// The selected source files, module-root-relative, sorted.
pub fn Inventory::selected_files(self : Inventory) -> Array[String] {
  let out = self.files.filter(f => f.selected).map(f => f.path)
  out.sort()
  out
}

///|
fn normalize_parts(path : String, allow_empty : Bool) -> Result[String, String] {
  if path == "" {
    return if allow_empty { Ok("") } else { Err("an empty path") }
  }
  if path.has_prefix("/") {
    return Err("an absolute path is not module-relative")
  }
  if path.contains("\\") {
    return Err("a backslash path is not a POSIX source path")
  }
  if path.contains(":") {
    return Err("a drive-qualified path is not module-relative")
  }
  let parts : Array[String] = []
  for part in path.split("/") {
    if part == "" || part == "." {
      continue
    }
    if part == ".." {
      if parts.length() == 0 {
        return Err("the path escapes the module root")
      }
      ignore(parts.pop())
      continue
    }
    parts.push(part.to_owned())
  }
  let joined = parts.join("/")
  if joined == "" && !allow_empty {
    Err("an empty path")
  } else {
    Ok(joined)
  }
}

///|
/// Normalizes a module-root-relative source path. `.` parts are removed,
/// `..` is rejected when it would leave the module root, and absolute,
/// drive-qualified and backslash paths are rejected.
pub fn normalize_source_path(path : String) -> Result[String, String] {
  normalize_parts(path, false)
}

///|
/// Normalizes a module-relative package identity. The empty string is the
/// package at the source root.
pub fn normalize_package_path(path : String) -> Result[String, String] {
  normalize_parts(path, true)
}

///|
fn kind_rank(kind : DeclarationKind) -> Int32 {
  match kind {
    Free => 0
    Inherent => 1
    TraitImpl => 2
  }
}

///|
/// The deterministic identity order: package, file, kind, owner, name, then
/// the source position. Display text is never used to compare identities.
pub fn compare_declaration_id(a : DeclarationId, b : DeclarationId) -> Int32 {
  let c = a.package_path.compare(b.package_path)
  if c != 0 {
    return c
  }
  let c = a.file.compare(b.file)
  if c != 0 {
    return c
  }
  let c = kind_rank(a.kind).compare(kind_rank(b.kind))
  if c != 0 {
    return c
  }
  let c = a.owner.compare(b.owner)
  if c != 0 {
    return c
  }
  let c = a.name.compare(b.name)
  if c != 0 {
    return c
  }
  let c = a.start_line.compare(b.start_line)
  if c != 0 {
    return c
  }
  a.start_col.compare(b.start_col)
}

///|
/// The package records, in deterministic path order.
pub fn Inventory::package_list(self : Inventory) -> Array[InventoryPackage] {
  self.packages.copy()
}

///|
/// The file records, in deterministic (package, path) order.
pub fn Inventory::file_list(self : Inventory) -> Array[InventoryFile] {
  self.files.copy()
}

///|
/// The declaration records, in deterministic identity order.
pub fn Inventory::declaration_list(self : Inventory) -> Array[Declaration] {
  self.declarations.copy()
}

///|
/// The retained diagnostics, in deterministic order.
pub fn Inventory::diagnostic_list(
  self : Inventory,
) -> Array[InventoryDiagnostic] {
  self.diagnostics.copy()
}

///|
pub fn DeclarationId::package_path(self : DeclarationId) -> String {
  self.package_path
}

///|
pub fn DeclarationId::file(self : DeclarationId) -> String {
  self.file
}

///|
pub fn DeclarationId::kind(self : DeclarationId) -> DeclarationKind {
  self.kind
}

///|
pub fn DeclarationId::owner(self : DeclarationId) -> String {
  self.owner
}

///|
pub fn DeclarationId::name(self : DeclarationId) -> String {
  self.name
}

///|
pub fn DeclarationId::start_line(self : DeclarationId) -> Int32 {
  self.start_line
}

///|
pub fn DeclarationId::start_col(self : DeclarationId) -> Int32 {
  self.start_col
}

///|
/// A stable non-cryptographic digest of a text. It is used for snapshot
/// identity and candidate ids, never as a security primitive.
pub fn digest_text(text : String) -> String {
  let mut h : Int64 = 1469598103934665603
  for c in text {
    h = (h ^ c.to_int().to_int64()) * 1099511628211
  }
  h.to_string()
}

///|
/// Finds a package record by module-relative identity.
pub fn Inventory::find_package_record(
  self : Inventory,
  path : String,
) -> InventoryPackage? {
  for pkg in self.packages {
    if pkg.path == path {
      return Some(pkg)
    }
  }
  None
}
