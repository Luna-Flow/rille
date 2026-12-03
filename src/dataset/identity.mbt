// The canonical encoding of the analysis configuration.
//
// Same framing as the source identity: an atom is its UTF-8 byte length, a
// colon and its bytes; a list is its tag, its element count and the
// concatenated items. Ordered data (the rules) keeps its order; set-like data
// (packages, files, entries, declarations) is sorted first. Declarations are
// encoded structurally, never by their display reference.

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
/// A commit is provenance, not content: a known hash is encoded, an unknown
/// one stays unknown. The reason text is not identity, and two unknown builds
/// are equally unknown.
fn encode_commit(commit : @graph.Commit) -> String {
  match commit {
    Known(hash) =>
      identity_list("commit/v1", [identity_atom("known"), identity_atom(hash)])
    Unknown(_) => identity_list("commit/v1", [identity_atom("unknown")])
  }
}

///|
/// One declaration, by its structured identity. `reference()` is display
/// text and never appears here.
fn encode_declaration(declaration : @inventory.DeclarationId) -> String {
  identity_list("declaration/v2", [
    identity_atom(declaration.package_path()),
    identity_atom(declaration.file()),
    identity_atom(declaration.kind().name()),
    identity_atom(declaration.owner()),
    identity_atom(declaration.name()),
    identity_atom(declaration.start_line().to_string()),
    identity_atom(declaration.start_col().to_string()),
  ])
}

///|
/// A sorted copy of `values`, so set-like selectors cannot change an identity
/// by being discovered in another order.
fn sorted_set(values : Array[String]) -> Array[String] {
  let copy = values.copy()
  copy.sort()
  copy
}

///|
/// The canonical encoding of the configuration. Everything that can change an
/// analysis result is included exactly once; nothing is included twice, so no
/// boundary between two lists can be confused with a value.
pub fn AnalysisConfiguration::encode(self : AnalysisConfiguration) -> String {
  let rules = self.rules.map(rule => {
    identity_list("rule/v1", [
      identity_atom(rule.id),
      identity_atom(rule.version),
    ])
  })
  let declarations = self.scope_declarations.copy()
  declarations.sort_by(@inventory.compare_declaration_id)
  identity_list("analysis-config/v2", [
    identity_atom(self.schema),
    identity_atom(self.analyzer_version),
    encode_commit(self.analyzer_commit),
    identity_atom(self.target),
    identity_atom(self.profile),
    identity_atom(self.finding_scope),
    identity_atom(self.depth.to_string()),
    identity_list("rules", rules),
    identity_atom(self.semantic_model_version),
    identity_atom(self.semantic_max_variables.to_string()),
    identity_atom(self.semantic_evaluation_budget.to_string()),
    identity_list(
      "scope-packages",
      sorted_set(self.scope_packages).map(identity_atom),
    ),
    identity_list(
      "scope-files",
      sorted_set(self.scope_files).map(identity_atom),
    ),
    identity_list(
      "scope-entries",
      sorted_set(self.scope_entries).map(identity_atom),
    ),
    identity_list(
      "declarations",
      declarations.map(declaration => encode_declaration(declaration)),
    ),
  ])
}

///|
/// The canonical encoding of an entry: its exact declaration and depth.
pub fn entry_identity_encoding(entry : EntryRef) -> String {
  identity_list("entry/v2", [
    encode_declaration(entry.declaration()),
    identity_atom(entry.depth().to_string()),
  ])
}

///|
/// The serialized entry identity: `entry-<sha256 of the canonical entry>`.
pub fn EntryRef::serialized_id(self : EntryRef) -> String {
  "entry-" + @inventory.digest_text(entry_identity_encoding(self))
}
