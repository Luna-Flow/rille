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
/// The exact, copyable identity of a declaration: its reference plus its kind.
/// Unlike `reference`, this parses back into exactly the same identity.
pub fn DeclarationId::canonical(self : DeclarationId) -> String {
  self.reference() + " kind=" + self.kind.name()
}

///|
/// The canonical encoding of a declaration inside a program model identity:
/// a length-framed `declaration/v2` list, so no two declarations share an
/// encoding by moving a character across a field boundary. `semantic` writes
/// it into every model it builds; readers compare it, never a display name.
pub fn DeclarationId::model_declaration(self : DeclarationId) -> String {
  @frame.identity_list("declaration/v2", [
    @frame.identity_atom(self.package_path),
    @frame.identity_atom(self.file),
    @frame.identity_atom(self.kind.name()),
    @frame.identity_atom(self.owner),
    @frame.identity_atom(self.name),
    @frame.identity_atom(self.start_line.to_string()),
    @frame.identity_atom(self.start_col.to_string()),
  ])
}

///|
fn parse_declaration_index(text : StringView) -> Result[Int32, String] {
  if text.length() == 0 || text.length() > 9 {
    return Err("not a non-negative integer: \{text}")
  }
  let mut value = 0
  for c in text {
    if c < '0' || c > '9' {
      return Err("not a non-negative integer: \{text}")
    }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }
  Ok(value)
}

///|
/// Parses `DeclarationId::canonical`. Anything that does not round-trip to the
/// same text is refused, so a near-miss can never select a different
/// declaration.
pub fn parse_canonical_declaration(
  text : String,
) -> Result[DeclarationId, String] {
  let marker = " kind="
  let marker_at = match text.rev_find(marker) {
    Some(index) => index
    None => return Err("the id has no ` kind=` suffix")
  }
  let body = text.clamped_view(end=marker_at).to_owned()
  let kind_text = text.clamped_view(start=marker_at + 6).to_owned()
  let kind = match kind_text {
    "fn" => Free
    "method" => Inherent
    "impl" => TraitImpl
    other => return Err("unknown declaration kind \{other}")
  }
  let space_at = match body.find(" ") {
    Some(index) => index
    None => return Err("the id has no display name")
  }
  let locator = body.clamped_view(end=space_at).to_owned()
  let display = body.clamped_view(start=space_at + 1).to_owned()
  let col_at = match locator.rev_find(":") {
    Some(index) => index
    None => return Err("the id has no column")
  }
  let col_text = locator.clamped_view(start=col_at + 1)
  let before_col = locator.clamped_view(end=col_at).to_owned()
  let line_at = match before_col.rev_find(":") {
    Some(index) => index
    None => return Err("the id has no line")
  }
  let line_text = before_col.clamped_view(start=line_at + 1)
  let rest = before_col.clamped_view(end=line_at).to_owned()
  let package_at = match rest.find(":") {
    Some(index) => index
    None => return Err("the id has no package")
  }
  let package_text = rest.clamped_view(end=package_at).to_owned()
  let file = rest.clamped_view(start=package_at + 1).to_owned()
  let start_line = match parse_declaration_index(line_text) {
    Ok(value) => value
    Err(reason) => return Err(reason)
  }
  let start_col = match parse_declaration_index(col_text) {
    Ok(value) => value
    Err(reason) => return Err(reason)
  }
  let package_path = if package_text == "<root>" { "" } else { package_text }
  let (owner, name) = match display.find("::") {
    Some(index) =>
      (
        display.clamped_view(end=index).to_owned(),
        display.clamped_view(start=index + 2).to_owned(),
      )
    None => ("", display)
  }
  if file == "" || name == "" {
    return Err("the id names no file or declaration")
  }
  let id = DeclarationId::new(
    package_path~,
    file~,
    kind~,
    owner~,
    name~,
    start_line~,
    start_col~,
  )
  if id.canonical() != text {
    return Err("the id is not in canonical form")
  }
  Ok(id)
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
  /// Whether its `#cfg` attributes admit the inventory's target.
  target : DeclarationTarget
}

///|
/// What a declaration's item-level `#cfg` condition says about the target
/// the inventory was read for. The file-level condition is the file's.
#derive(Eq, Debug)
pub(all) enum DeclarationTarget {
  /// No `#cfg`, or one that holds for the target.
  Included
  /// A `#cfg` that does not hold for the target, as written: the declaration
  /// is not part of this target's build and is not an eligible entry.
  Excluded(String)
  /// A `#cfg` this reader does not understand, as written: the declaration is
  /// kept, and its analysis is partial.
  Unknown(String)
}

///|
/// Whether the declaration can be an entry: it has a body and its `#cfg`
/// does not exclude the target.
pub fn Declaration::is_entry(self : Declaration) -> Bool {
  self.has_body && !(self.target is Excluded(_))
}

///|
pub fn Declaration::target(self : Declaration) -> DeclarationTarget {
  self.target
}

///|
/// The resolver's exact identity of this declaration, in the package
/// `full_package` (the declaration's package as a full path).
pub fn DeclarationId::exact_definition(
  self : DeclarationId,
  full_package~ : String,
) -> @resolve.ExactDefinitionKey {
  {
    package_path: full_package,
    file: self.file,
    kind: match self.kind {
      Free => @resolve.DefinitionKind::Free
      Inherent => Inherent
      TraitImpl => TraitImpl
    },
    owner: self.owner,
    name: self.name,
    start_line: self.start_line,
    start_col: self.start_col,
  }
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
  /// A declaration whose item-level `#cfg` does not hold for the target: it
  /// is not built, so it is not an entry. Recorded so that the declarations
  /// left out of the entries stay counted.
  TargetExcludedDeclaration
}

///|
pub fn InventoryDiagnosticKind::text(self : InventoryDiagnosticKind) -> String {
  match self {
    Parser => "parser"
    Unreadable => "unreadable"
    MissingPackage => "missing_package"
    UnknownTarget => "unknown_target"
    DuplicateDeclaration => "duplicate_declaration"
    TargetExcludedDeclaration => "target_excluded_declaration"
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
  /// The analysis was not requested for this dimension (e.g. semantic
  /// coverage under a structural-only profile).
  NotRequested
}

///|
pub fn CoverageStatus::text(self : CoverageStatus) -> String {
  match self {
    Complete => "complete"
    Partial => "partial"
    Failed => "failed"
    NotRun => "not_run"
    NotRequested => "not_requested"
  }
}

///|
/// A typed coverage record. Every accounting counter is derived from these
/// records, never maintained by hand.
#derive(Debug)
pub struct CoverageRecord {
  scope_kind : String
  scope_id : String
  dimension : String
  status : CoverageStatus
  reasons : Array[String]
}

///|
pub fn CoverageRecord::new(
  scope_kind~ : String,
  scope_id~ : String,
  dimension~ : String,
  status~ : CoverageStatus,
  reasons~ : Array[String],
) -> CoverageRecord {
  { scope_kind, scope_id, dimension, status, reasons: reasons.copy(), }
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
      NotRequested => ()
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
/// Every declaration that can be an entry: a function or method with a body
/// that exists for the inventory's target.
pub fn Inventory::entries(self : Inventory) -> Array[Declaration] {
  self.declarations.filter(d => d.is_entry())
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
fn rotr32(value : UInt32, count : Int32) -> UInt32 {
  (value >> count) | (value << (32 - count))
}

///|
fn sha256_hex(bytes : Bytes) -> String {
  let message = bytes.to_array()
  message.push(b'\x80')
  while message.length() % 64 != 56 {
    message.push(b'\x00')
  }
  let bits : Int64 = bytes.length().to_int64() * 8
  for i in 0..<8 {
    message.push(((bits >> ((7 - i) * 8)) & 0xFF).to_byte())
  }
  let k : Array[UInt32] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
    0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
    0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
    0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
    0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
    0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
    0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
    0xc67178f2,
  ]
  let mut h0 : UInt32 = 0x6a09e667
  let mut h1 : UInt32 = 0xbb67ae85
  let mut h2 : UInt32 = 0x3c6ef372
  let mut h3 : UInt32 = 0xa54ff53a
  let mut h4 : UInt32 = 0x510e527f
  let mut h5 : UInt32 = 0x9b05688c
  let mut h6 : UInt32 = 0x1f83d9ab
  let mut h7 : UInt32 = 0x5be0cd19
  for chunk in 0..<(message.length() / 64) {
    let start = chunk * 64
    let w : Array[UInt32] = Array::make(64, 0)
    for i in 0..<16 {
      let at = start + i * 4
      w[i] = (message[at].to_uint() << 24) |
        (message[at + 1].to_uint() << 16) |
        (message[at + 2].to_uint() << 8) |
        message[at + 3].to_uint()
    }
    for i in 16..<64 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i in 0..<64 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFF) & g)
      let temp1 = h + s1 + ch + k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
  }
  let words = [h0, h1, h2, h3, h4, h5, h6, h7]
  let hex = "0123456789abcdef"
  let out = StringBuilder()
  for word in words {
    for shift in [24, 16, 8, 0] {
      let byte = (word >> shift) & 0xFF
      let high = (byte >> 4).reinterpret_as_int()
      let low = (byte & 0xF).reinterpret_as_int()
      out.write_string(hex.clamped_view(start=high, end=high + 1).to_owned())
      out.write_string(hex.clamped_view(start=low, end=low + 1).to_owned())
    }
  }
  out.to_string()
}

///|
/// The SHA-256 identity of a text, as lowercase hexadecimal.
pub fn digest_text(text : String) -> String {
  sha256_hex(@utf8.encode(text))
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
