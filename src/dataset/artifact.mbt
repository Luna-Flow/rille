// Artifact identity and the two stages of dataset identity.
//
// `analysis_key` names the inputs (source snapshot and configuration);
// `dataset_id` names the exact stored bytes (analysis key plus every artifact
// digest). A file that contains `dataset_id` is never an input to that id, so
// the two stages cannot become circular.

///|
/// One stored artifact: its normalized relative path, what it holds, the
/// exact bytes and, for JSONL, the number of records.
#derive(Eq, Debug)
pub struct ArtifactRef {
  path : String
  kind : String
  owner : String?
  bytes : Int32
  sha256 : String
  records : Int32?
}

///|
pub fn ArtifactRef::new(
  path~ : String,
  kind~ : String,
  owner~ : String?,
  content~ : String,
  records~ : Int32?,
) -> ArtifactRef {
  {
    path,
    kind,
    owner,
    bytes: @utf8.encode(content).length(),
    sha256: @inventory.digest_text(content),
    records,
  }
}

///|
pub fn ArtifactRef::path(self : ArtifactRef) -> String {
  self.path
}

///|
pub fn ArtifactRef::kind(self : ArtifactRef) -> String {
  self.kind
}

///|
pub fn ArtifactRef::owner(self : ArtifactRef) -> String? {
  self.owner
}

///|
pub fn ArtifactRef::bytes(self : ArtifactRef) -> Int32 {
  self.bytes
}

///|
pub fn ArtifactRef::sha256(self : ArtifactRef) -> String {
  self.sha256
}

///|
pub fn ArtifactRef::records(self : ArtifactRef) -> Int32? {
  self.records
}

///|
fn ArtifactRef::encode(self : ArtifactRef) -> String {
  identity_list("artifact/v1", [
    identity_atom(self.path),
    identity_atom(self.kind),
    identity_atom(self.owner.unwrap_or("")),
    identity_atom(self.bytes.to_string()),
    identity_atom(self.sha256),
    identity_atom(self.records.map(count => count.to_string()).unwrap_or("")),
  ])
}

///|
/// Refs in canonical order: by path, which is unique in a valid dataset.
pub fn sorted_refs(refs : Array[ArtifactRef]) -> Array[ArtifactRef] {
  let copy = refs.copy()
  copy.sort_by((a, b) => a.path.compare(b.path))
  copy
}

///|
/// The analysis key: what inputs produced a dataset, independent of its bytes.
pub fn analysis_key(source_id : String, config_id : String) -> String {
  "analysis-" +
  @inventory.digest_text(
    identity_list("analysis-key/v2", [
      identity_atom(source_id),
      identity_atom(config_id),
    ]),
  )
}

///|
/// The dataset revision: the analysis key plus the exact artifact set.
pub fn dataset_revision(key : String, refs : Array[ArtifactRef]) -> String {
  "dataset-" +
  @inventory.digest_text(
    identity_list("dataset/v2", [
      identity_atom(key),
      identity_list("artifacts", sorted_refs(refs).map(item => item.encode())),
    ]),
  )
}

///|
/// The JSON form of one artifact reference.
pub fn ArtifactRef::to_json(self : ArtifactRef) -> Json {
  let m : Map[String, Json] = Map([])
  m["path"] = Json::string(self.path)
  m["kind"] = Json::string(self.kind)
  match self.owner {
    Some(owner) => m["owner"] = Json::string(owner)
    None => ()
  }
  m["bytes"] = Json::number(self.bytes.to_double())
  m["sha256"] = Json::string(self.sha256)
  match self.records {
    Some(records) => m["records"] = Json::number(records.to_double())
    None => ()
  }
  Json::object(m)
}

///|
/// The number of non-empty records in JSON Lines text.
pub fn jsonl_record_count(text : String) -> Int32 {
  let mut count = 0
  for line in text.split("\n") {
    if line.trim() != "" {
      count += 1
    }
  }
  count
}
