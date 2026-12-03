// The canonical identity of the module inputs an analysis read, and the
// encoding it is computed with.
//
// An atom is its UTF-8 byte length, a colon and its bytes; a list is its tag,
// its element count and the concatenated items. Concatenation is therefore
// unambiguous, and no identity depends on map iteration order, JSON key order,
// `Show`, an absolute machine path or an error message. Error text lives in
// `diagnostics`, outside the identity. Incomplete input sets are marked
// incomplete instead of being hashed as if they were complete.

///|
fn identity_atom(text : String) -> String {
  @utf8.encode(text).length().to_string() + ":" + text
}

///|
fn identity_list(tag : String, items : Array[String]) -> String {
  let body = StringBuilder()
  for item in items {
    body.write_string(item)
  }
  identity_atom(tag) +
  identity_atom(items.length().to_string()) +
  body.to_string()
}

///|
/// The kind of an input the analyzer read.
#derive(Eq, Debug)
pub(all) enum InputKind {
  /// The module's `moon.mod`.
  ModuleConfig
  /// A package's `moon.pkg`, including one that is missing or broken.
  PackageConfig
  /// One source file.
  Source
}

///|
pub fn InputKind::text(self : InputKind) -> String {
  match self {
    ModuleConfig => "module_config"
    PackageConfig => "package_config"
    Source => "source"
  }
}

///|
fn InputKind::rank(self : InputKind) -> Int32 {
  match self {
    ModuleConfig => 0
    PackageConfig => 1
    Source => 2
  }
}

///|
/// What reading an input produced. `Read` and `Invalid` keep the digest of the
/// exact bytes read; `Missing` and `Unreadable` mean no bytes were available,
/// and the two are never collapsed into each other.
#derive(Eq, Debug)
pub(all) enum InputState {
  Read(String)
  Missing
  Unreadable
  /// The bytes were read but did not parse; the digest still identifies them.
  Invalid(String)
}

///|
pub fn InputState::text(self : InputState) -> String {
  match self {
    Read(_) => "read"
    Missing => "missing"
    Unreadable => "unreadable"
    Invalid(_) => "invalid"
  }
}

///|
/// The content digest of the state, empty when there were no bytes.
pub fn InputState::digest(self : InputState) -> String {
  match self {
    Read(digest) => digest
    Invalid(digest) => digest
    Missing | Unreadable => ""
  }
}

///|
fn InputState::encode(self : InputState) -> String {
  identity_list("input-state/v1", [
    identity_atom(self.text()),
    identity_atom(self.digest()),
  ])
}

///|
/// One input, as it was read: its module-relative path, its kind, the state of
/// the read and the target selection that applied to it.
#derive(Eq, Debug)
pub struct InputRecord {
  relative_path : String
  kind : InputKind
  state : InputState
  target_condition : @config.TargetCondition?
  target_unknown : Bool
}

///|
pub fn InputRecord::new(
  relative_path~ : String,
  kind~ : InputKind,
  state~ : InputState,
  target_condition~ : @config.TargetCondition?,
  target_unknown~ : Bool,
) -> InputRecord {
  { relative_path, kind, state, target_condition, target_unknown, }
}

///|
pub fn InputRecord::relative_path(self : InputRecord) -> String {
  self.relative_path
}

///|
pub fn InputRecord::kind(self : InputRecord) -> InputKind {
  self.kind
}

///|
pub fn InputRecord::state(self : InputRecord) -> InputState {
  self.state
}

///|
pub fn InputRecord::target_condition(
  self : InputRecord,
) -> @config.TargetCondition? {
  self.target_condition
}

///|
pub fn InputRecord::target_unknown(self : InputRecord) -> Bool {
  self.target_unknown
}

///|
fn InputRecord::encode(self : InputRecord) -> String {
  identity_list("input/v1", [
    identity_atom(self.relative_path),
    identity_atom(self.kind.text()),
    self.state.encode(),
    encode_target_state(self.target_condition, self.target_unknown),
  ])
}

///|
/// `none`, `condition` and `unknown` are different tags: a file with no target
/// condition is not a file whose condition could not be read.
fn encode_target_state(
  condition : @config.TargetCondition?,
  unknown : Bool,
) -> String {
  if unknown {
    return identity_list("target-state/v1", [identity_atom("unknown")])
  }
  match condition {
    None => identity_list("target-state/v1", [identity_atom("none")])
    Some(value) =>
      identity_list("target-state/v1", [
        identity_atom("condition"),
        value.encode(),
      ])
  }
}

///|
/// A source input manifest that cannot be used: two records claim the same
/// path and kind but describe different content.
pub suberror InputIdentityError {
  DuplicateInput(path~ : String, kind~ : String)
  /// The manifest does not describe the repository it is attached to.
  ManifestMismatch(field~ : String, manifest~ : String, repository~ : String)
}

///|
pub impl Show for InputIdentityError with fn output(self, logger) {
  match self {
    DuplicateInput(path~, kind~) =>
      logger.write_string(
        "two \{kind} inputs at `\{path}` describe different content",
      )
    ManifestMismatch(field~, manifest~, repository~) =>
      logger.write_string(
        "the source input manifest has \{field} `\{manifest}`, the repository `\{repository}`",
      )
  }
}

///|
/// The immutable record of every module input an analysis read.
#derive(Debug)
pub struct SourceInputManifest {
  origin : String
  module_name : String
  source_dir : String
  target : String
  /// False when discovery could not cover the whole module. An incomplete
  /// manifest never claims equivalence with a complete one.
  discovery_complete : Bool
  inputs : Array[InputRecord]
  /// Read errors and parse errors, kept out of the identity.
  diagnostics : Array[String]
}

///|
/// Sorts inputs into their canonical order. Two records with the same path and
/// kind are an error unless they encode identically; a duplicate is never
/// silently overwritten.
fn sorted_inputs(
  inputs : Array[InputRecord],
) -> Array[InputRecord] raise InputIdentityError {
  let copy = inputs.copy()
  copy.sort_by((a, b) => {
    let c = a.relative_path.compare(b.relative_path)
    if c != 0 {
      return c
    }
    let c = a.kind.rank().compare(b.kind.rank())
    if c != 0 {
      return c
    }
    a.encode().compare(b.encode())
  })
  for i in 1..<copy.length() {
    let previous = copy[i - 1]
    let current = copy[i]
    if previous.relative_path == current.relative_path &&
      previous.kind == current.kind {
      raise DuplicateInput(path=current.relative_path, kind=current.kind.text())
    }
  }
  copy
}

///|
pub fn SourceInputManifest::new(
  origin~ : String,
  module_name~ : String,
  source_dir~ : String,
  target~ : String,
  discovery_complete~ : Bool,
  inputs~ : Array[InputRecord],
  diagnostics~ : Array[String],
) -> SourceInputManifest raise InputIdentityError {
  {
    origin,
    module_name,
    source_dir,
    target,
    discovery_complete,
    inputs: sorted_inputs(inputs),
    diagnostics: diagnostics.copy(),
  }
}

///|
/// Used only where the records are built here and cannot collide.
fn manifest_unchecked(
  origin~ : String,
  module_name~ : String,
  source_dir~ : String,
  target~ : String,
  discovery_complete~ : Bool,
  inputs~ : Array[InputRecord],
  diagnostics~ : Array[String],
) -> SourceInputManifest {
  let sorted = inputs.copy()
  sorted.sort_by((a, b) => {
    let c = a.relative_path.compare(b.relative_path)
    if c != 0 {
      return c
    }
    a.encode().compare(b.encode())
  })
  {
    origin,
    module_name,
    source_dir,
    target,
    discovery_complete,
    inputs: sorted,
    diagnostics: diagnostics.copy(),
  }
}

///|
pub fn SourceInputManifest::origin(self : SourceInputManifest) -> String {
  self.origin
}

///|
pub fn SourceInputManifest::module_name(self : SourceInputManifest) -> String {
  self.module_name
}

///|
pub fn SourceInputManifest::source_dir(self : SourceInputManifest) -> String {
  self.source_dir
}

///|
pub fn SourceInputManifest::target(self : SourceInputManifest) -> String {
  self.target
}

///|
pub fn SourceInputManifest::discovery_complete(
  self : SourceInputManifest,
) -> Bool {
  self.discovery_complete
}

///|
pub fn SourceInputManifest::inputs(
  self : SourceInputManifest,
) -> Array[InputRecord] {
  self.inputs.copy()
}

///|
pub fn SourceInputManifest::diagnostics(
  self : SourceInputManifest,
) -> Array[String] {
  self.diagnostics.copy()
}

///|
/// The canonical encoding of this manifest.
pub fn SourceInputManifest::encode(self : SourceInputManifest) -> String {
  let discovery = if self.discovery_complete {
    "discovery/complete"
  } else {
    "discovery/incomplete"
  }
  identity_list("source/v2", [
    identity_atom(self.origin),
    identity_atom(self.module_name),
    identity_atom(self.source_dir),
    identity_atom(self.target),
    identity_atom(discovery),
    identity_list("inputs", self.inputs.map(input => input.encode())),
  ])
}

///|
pub fn SourceInputManifest::digest(self : SourceInputManifest) -> String {
  digest_text(self.encode())
}

///|
/// The source snapshot identity: `snapshot-<sha256 of the canonical inputs>`.
pub fn SourceInputManifest::id(self : SourceInputManifest) -> String {
  "snapshot-" + self.digest()
}
