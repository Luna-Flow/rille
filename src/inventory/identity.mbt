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
/// the read and the canonical encoding of the target selection that applied.
#derive(Eq, Debug)
pub struct InputRecord {
  relative_path : String
  kind : InputKind
  state : InputState
  /// The canonical target-state encoding; a condition, `none` or `unknown`.
  target : String
}

///|
pub fn InputRecord::new(
  relative_path~ : String,
  kind~ : InputKind,
  state~ : InputState,
  target_condition~ : @config.TargetCondition?,
  target_unknown~ : Bool,
) -> InputRecord {
  {
    relative_path,
    kind,
    state,
    target: encode_target_state(target_condition, target_unknown),
  }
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
/// The canonical target-state encoding of this record.
pub fn InputRecord::target(self : InputRecord) -> String {
  self.target
}

///|
fn InputRecord::encode(self : InputRecord) -> String {
  identity_list("input/v1", [
    identity_atom(self.relative_path),
    identity_atom(self.kind.text()),
    self.state.encode(),
    self.target,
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
  /// A stored manifest is not valid.
  MalformedInput(message~ : String)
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
    MalformedInput(message~) =>
      logger.write_string("malformed source input manifest: " + message)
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
  /// Directories discovery could not list or classify. Non-empty exactly
  /// when `discovery_complete` is false for a disk manifest of this release.
  discovery_failures : Array[DiscoveryFailure]
}

///|
/// A directory entry that discovery could not list or classify. It is not an
/// exclusion: the files below it are unknown, so the selection over this
/// snapshot is not known to be complete. `path` is relative to the module
/// root; `code` is `list_directory_failed` or `classify_entry_failed`.
#derive(Eq, Debug)
pub struct DiscoveryFailure {
  path : String
  code : String
  message : String
}

///|
/// The codes a discovery failure can carry.
pub let discovery_failure_codes : Array[String] = [
  "list_directory_failed", "classify_entry_failed",
]

///|
pub fn DiscoveryFailure::new(
  path~ : String,
  code~ : String,
  message~ : String,
) -> DiscoveryFailure {
  { path, code, message, }
}

///|
pub fn DiscoveryFailure::path(self : DiscoveryFailure) -> String {
  self.path
}

///|
pub fn DiscoveryFailure::code(self : DiscoveryFailure) -> String {
  self.code
}

///|
pub fn DiscoveryFailure::message(self : DiscoveryFailure) -> String {
  self.message
}

///|
/// The identity form: the path and code. The message is the platform's text
/// and stays a diagnostic.
fn DiscoveryFailure::encode(self : DiscoveryFailure) -> String {
  identity_list("discovery-failure/v1", [
    identity_atom(self.path),
    identity_atom(self.code),
  ])
}

///|
fn sorted_failures(
  failures : Array[DiscoveryFailure],
) -> Array[DiscoveryFailure] raise InputIdentityError {
  let copy = failures.copy()
  copy.sort_by((a, b) => {
    let c = a.path.compare(b.path)
    if c != 0 {
      c
    } else {
      a.code.compare(b.code)
    }
  })
  for failure in copy {
    if !discovery_failure_codes.contains(failure.code) {
      raise MalformedInput(
        message="unknown discovery failure code `" + failure.code + "`",
      )
    }
  }
  for i in 1..<copy.length() {
    if copy[i - 1].path == copy[i].path && copy[i - 1].code == copy[i].code {
      raise MalformedInput(
        message="two discovery failures at `" + copy[i].path + "`",
      )
    }
  }
  copy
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
  discovery_failures~ : Array[DiscoveryFailure] = [],
) -> SourceInputManifest raise InputIdentityError {
  // A recorded failure and a complete discovery contradict each other.
  if discovery_complete && discovery_failures.length() > 0 {
    raise MalformedInput(
      message="discovery is complete but records \{discovery_failures.length()} failure(s)",
    )
  }
  {
    origin,
    module_name,
    source_dir,
    target,
    discovery_complete,
    inputs: sorted_inputs(inputs),
    diagnostics: diagnostics.copy(),
    discovery_failures: sorted_failures(discovery_failures),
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
    discovery_failures: [],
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
/// The directories discovery could not list or classify, by path.
pub fn SourceInputManifest::discovery_failures(
  self : SourceInputManifest,
) -> Array[DiscoveryFailure] {
  self.discovery_failures.copy()
}

///|
/// The canonical encoding of this manifest.
pub fn SourceInputManifest::encode(self : SourceInputManifest) -> String {
  let discovery = if self.discovery_complete {
    "discovery/complete"
  } else {
    "discovery/incomplete"
  }
  let parts = [
    identity_atom(self.origin),
    identity_atom(self.module_name),
    identity_atom(self.source_dir),
    identity_atom(self.target),
    identity_atom(discovery),
    identity_list("inputs", self.inputs.map(input => input.encode())),
  ]
  // Added only when present, so a complete discovery keeps its released id.
  if self.discovery_failures.length() > 0 {
    parts.push(
      identity_list(
        "discovery-failures",
        self.discovery_failures.map(failure => failure.encode()),
      ),
    )
  }
  identity_list("source/v2", parts)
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

///|
/// The JSON transport form of one input record. The target selection is stored
/// as its canonical encoding, so a stored manifest can be re-encoded exactly
/// without re-reading any file or rebuilding a condition tree.
fn input_record_json(record : InputRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["path"] = Json::string(record.relative_path)
  m["kind"] = Json::string(record.kind.text())
  let state : Map[String, Json] = Map([])
  state["state"] = Json::string(record.state.text())
  match record.state.digest() {
    "" => ()
    digest => state["digest"] = Json::string(digest)
  }
  m["read"] = Json::object(state)
  m["target"] = Json::string(record.target)
  Json::object(m)
}

///|
fn state_of_json(json : Json) -> InputState raise InputIdentityError {
  let kind = match json {
    Json::Object(map) =>
      match map.get("state") {
        Some(Json::String(value)) => value
        _ => raise MalformedInput(message="an input record has no read state")
      }
    _ => raise MalformedInput(message="an input record is not an object")
  }
  let digest = match json {
    Json::Object(map) =>
      match map.get("digest") {
        Some(Json::String(value)) => Some(value)
        Some(_) =>
          raise MalformedInput(message="an input digest is not a string")
        None => None
      }
    _ => None
  }
  match kind {
    "read" =>
      match digest {
        Some(value) => Read(value)
        None => raise MalformedInput(message="a read input has no digest")
      }
    "invalid" =>
      match digest {
        Some(value) => Invalid(value)
        None => raise MalformedInput(message="an invalid input has no digest")
      }
    "missing" =>
      match digest {
        Some(_) => raise MalformedInput(message="a missing input has a digest")
        None => Missing
      }
    "unreadable" =>
      match digest {
        Some(_) =>
          raise MalformedInput(message="an unreadable input has a digest")
        None => Unreadable
      }
    other => raise MalformedInput(message="unknown read state `" + other + "`")
  }
}

///|
/// The stored form of a source input manifest.
pub fn SourceInputManifest::to_json(self : SourceInputManifest) -> Json {
  let m : Map[String, Json] = Map([])
  m["format_version"] = Json::string("source-inputs/1")
  m["origin"] = Json::string(self.origin)
  m["module"] = Json::string(self.module_name)
  m["source_dir"] = Json::string(self.source_dir)
  m["target"] = Json::string(self.target)
  m["discovery_complete"] = Json::boolean(self.discovery_complete)
  m["inputs"] = Json::array(self.inputs.map(input_record_json))
  m["diagnostics"] = Json::array(self.diagnostics.map(Json::string))
  if self.discovery_failures.length() > 0 {
    m["discovery_failures"] = Json::array(
      self.discovery_failures.map(failure => {
        Json::object(
          Map([
            ("path", Json::string(failure.path)),
            ("code", Json::string(failure.code)),
            ("message", Json::string(failure.message)),
          ]),
        )
      }),
    )
  }
  Json::object(m)
}

///|
/// Reads back a stored manifest. Every required field is checked; an invalid
/// manifest raises instead of becoming an empty one.
pub fn SourceInputManifest::from_json(
  json : Json,
) -> SourceInputManifest raise InputIdentityError {
  let object = match json {
    Json::Object(map) => map
    _ => raise MalformedInput(message="the source inputs are not an object")
  }
  let required_string = (key : String) => {
    match object.get(key) {
      Some(Json::String(value)) => value
      Some(_) => raise MalformedInput(message="`" + key + "` is not a string")
      None => raise MalformedInput(message="missing `" + key + "`")
    }
  }
  let version = required_string("format_version")
  if version != "source-inputs/1" {
    raise MalformedInput(message="unsupported format version `" + version + "`")
  }
  let complete = match object.get("discovery_complete") {
    Some(Json::True) => true
    Some(Json::False) => false
    Some(_) =>
      raise MalformedInput(message="`discovery_complete` is not a boolean")
    None => raise MalformedInput(message="missing `discovery_complete`")
  }
  let inputs : Array[InputRecord] = []
  match object.get("inputs") {
    Some(Json::Array(values)) =>
      for value in values {
        let input = match value {
          Json::Object(fields) => fields
          _ => raise MalformedInput(message="an input is not an object")
        }
        let path = match input.get("path") {
          Some(Json::String(value)) => value
          _ => raise MalformedInput(message="an input has no path")
        }
        let kind = match input.get("kind") {
          Some(Json::String("module_config")) => ModuleConfig
          Some(Json::String("package_config")) => PackageConfig
          Some(Json::String("source")) => Source
          Some(_) => raise MalformedInput(message="unknown input kind")
          None => raise MalformedInput(message="an input has no kind")
        }
        let target = match input.get("target") {
          Some(Json::String(value)) => value
          _ => raise MalformedInput(message="an input has no target state")
        }
        let state = match input.get("read") {
          Some(value) => state_of_json(value)
          None => raise MalformedInput(message="an input has no read state")
        }
        inputs.push({ relative_path: path, kind, state, target, })
      }
    Some(_) => raise MalformedInput(message="`inputs` is not an array")
    None => raise MalformedInput(message="missing `inputs`")
  }
  let diagnostics : Array[String] = []
  match object.get("diagnostics") {
    Some(Json::Array(values)) =>
      for value in values {
        match value {
          Json::String(text) => diagnostics.push(text)
          _ => raise MalformedInput(message="a diagnostic is not a string")
        }
      }
    Some(_) => raise MalformedInput(message="`diagnostics` is not an array")
    None => ()
  }
  let discovery_failures : Array[DiscoveryFailure] = []
  match object.get("discovery_failures") {
    Some(Json::Array(values)) => {
      if values.length() == 0 {
        raise MalformedInput(
          message="`discovery_failures` is present but empty",
        )
      }
      for value in values {
        let fields = match value {
          Json::Object(fields) => fields
          _ =>
            raise MalformedInput(message="a discovery failure is not an object")
        }
        if fields.length() != 3 {
          raise MalformedInput(
            message="a discovery failure has missing or unknown fields",
          )
        }
        let text = (key : String) => {
          match fields.get(key) {
            Some(Json::String(value)) => value
            _ =>
              raise MalformedInput(
                message="a discovery failure has no string `" + key + "`",
              )
          }
        }
        discovery_failures.push({
          path: text("path"),
          code: text("code"),
          message: text("message"),
        })
      }
    }
    Some(_) =>
      raise MalformedInput(message="`discovery_failures` is not an array")
    None => ()
  }
  SourceInputManifest::new(
    discovery_failures~,
    origin=required_string("origin"),
    module_name=required_string("module"),
    source_dir=required_string("source_dir"),
    target=required_string("target"),
    discovery_complete=complete,
    inputs~,
    diagnostics~,
  )
}
