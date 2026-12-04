// The typed subject of an evidence record, read back strictly. A record
// without a `subject` field predates typed subjects (or was produced without
// one): it stays readable as an observation, but no consumer may treat it as a
// scoped proof. A record with a `subject` field must decode completely, name
// only the owning candidate's exact sites, and be bound to the dataset's own
// source snapshot and target; anything else is an error, never a guess.

///|
fn subject_error(what : String, message : String) -> String {
  "\{what}: the evidence subject \{message}"
}

///|
/// The candidate's own sites as stored: (site text, pkg, function, path,
/// declaration reference or empty, unresolved occurrence or `None`).
fn stored_candidate_sites(
  candidate : Json,
) -> Result[
  Array[(String, String, String, String, String, (String, String)?)],
  String,
] {
  match unresolved_relation_errors(candidate) {
    [problem, ..] => return Err(problem)
    [] => ()
  }
  let out : Array[(String, String, String, String, String, (String, String)?)] = []
  match json_field(candidate, "sites") {
    Some(Json::Array(items)) =>
      for item in items {
        let text = (key : String) => {
          match json_field(item, key) {
            Some(Json::String(value)) => value
            _ => ""
          }
        }
        let entry = (
          text("site"),
          text("package"),
          text("function"),
          text("path"),
          text("declaration"),
          match decode_unresolved(item) {
            Ok(value) => value
            Err(_) => return Err("has a malformed unresolved occurrence")
          },
        )
        if !out.contains(entry) {
          out.push(entry)
        }
      }
    _ => ()
  }
  Ok(out)
}

///|
/// Decodes `declaration_id_json` strictly: every field present with its type,
/// a known kind, and nothing else.
fn decode_declaration_id(json : Json) -> @inventory.DeclarationId? {
  let map = match json {
    Json::Object(map) => map
    _ => return None
  }
  if map.length() != 6 {
    return None
  }
  let text = (key : String) => {
    match map.get(key) {
      Some(Json::String(value)) => Some(value)
      _ => None
    }
  }
  let kind = match text("kind") {
    Some("fn") => @inventory.DeclarationKind::Free
    Some("method") => @inventory.DeclarationKind::Inherent
    Some("impl") => @inventory.DeclarationKind::TraitImpl
    _ => return None
  }
  let (line, col) = match map.get("start") {
    Some(Json::Array([Json::Number(line, ..), Json::Number(col, ..)])) =>
      (line, col)
    _ => return None
  }
  if line != line.to_int().to_double() || col != col.to_int().to_double() {
    return None
  }
  match (text("package"), text("file"), text("owner"), text("name")) {
    (Some(package_path), Some(file), Some(owner), Some(name)) => {
      let id = @inventory.DeclarationId::new(
        package_path~,
        file~,
        kind~,
        owner~,
        name~,
        start_line=line.to_int(),
        start_col=col.to_int(),
      )
      // The kind spelled back must be the stored spelling.
      if id.kind().name() != text("kind").unwrap() {
        return None
      }
      Some(id)
    }
    _ => None
  }
}

///|
/// The manifest's analysis target, from the snapshot it records.
fn manifest_target(manifest : Json) -> String {
  match json_field(at(manifest, "snapshot"), "target") {
    Some(Json::String(text)) => text
    _ => ""
  }
}

///|
/// Decodes the subject of one stored record. `Ok(None)` when the record has no
/// subject field at all; an error for every malformed or foreign subject.
pub fn decode_evidence_subject(
  record : Json,
  candidate : Json,
  source_snapshot~ : String,
  target~ : String,
  what~ : String,
) -> Result[EvidenceSubject?, String] {
  let subject = match json_field(record, "subject") {
    None => return Ok(None)
    Some(Json::Object(_) as value) => value
    Some(_) => return Err(subject_error(what, "is not an object"))
  }
  match json_field(subject, "schema") {
    Some(Json::String(text)) if text == evidence_subject_schema => ()
    _ =>
      return Err(
        subject_error(what, "does not name schema \{evidence_subject_schema}"),
      )
  }
  let scope = match json_field(subject, "scope") {
    Some(Json::String(text)) =>
      match SubjectScope::parse(text) {
        Some(scope) => scope
        None =>
          return Err(subject_error(what, "has an unknown scope `\{text}`"))
      }
    _ => return Err(subject_error(what, "has no scope"))
  }
  match json_field(subject, "source_snapshot") {
    Some(Json::String(text)) if text == source_snapshot => ()
    _ => return Err(subject_error(what, "names another source snapshot"))
  }
  match json_field(subject, "target") {
    Some(Json::String(text)) if text == target => ()
    _ => return Err(subject_error(what, "names another target"))
  }
  let owned = match stored_candidate_sites(candidate) {
    Ok(sites) => sites
    Err(problem) =>
      return Err(subject_error(what, "belongs to a candidate that \{problem}"))
  }
  let sites : Array[SiteRef] = []
  let items = match json_field(subject, "sites") {
    Some(Json::Array(items)) => items
    _ => return Err(subject_error(what, "has no site array"))
  }
  for item in items {
    let text = (key : String) => {
      match json_field(item, key) {
        Some(Json::String(value)) => Some(value)
        _ => None
      }
    }
    let (site_text, pkg, function, path) = match
      (text("site"), text("package"), text("function"), text("path")) {
      (Some(a), Some(b), Some(c), Some(d)) => (a, b, c, d)
      _ => return Err(subject_error(what, "has a malformed site"))
    }
    let declaration = match json_field(item, "declaration") {
      Some(Json::Object(_) as value) =>
        match decode_declaration_id(value) {
          Some(id) => Some(id)
          None => return Err(subject_error(what, "has an invalid declaration"))
        }
      Some(Json::Null) => None
      _ => return Err(subject_error(what, "has a site without a declaration"))
    }
    let unresolved = match decode_unresolved(item) {
      Ok(value) => value
      Err(_) =>
        return Err(subject_error(what, "has an invalid unresolved occurrence"))
    }
    let site = SiteRef::new(
      function_package=pkg,
      function_name=function,
      path~,
      declaration~,
      unresolved?,
    )
    if site.text() != site_text {
      return Err(subject_error(what, "has a site whose text does not match"))
    }
    let reference = match declaration {
      Some(id) => id.reference()
      None => ""
    }
    if !owned.contains((site_text, pkg, function, path, reference, unresolved)) {
      return Err(
        subject_error(what, "names a site that is not one of the candidate's"),
      )
    }
    if sites.contains(site) {
      return Err(subject_error(what, "names one site twice"))
    }
    sites.push(site)
  }
  match scope {
    AllSites =>
      if sites.length() != owned.length() {
        return Err(
          subject_error(what, "is all_sites but does not list every site"),
        )
      }
    SitePair =>
      if sites.length() != 2 {
        return Err(subject_error(what, "is site_pair but names not two sites"))
      }
    ExactSite =>
      if sites.length() != 1 {
        return Err(subject_error(what, "is exact_site but names not one site"))
      }
  }
  let path = match json_field(subject, "path") {
    None => None
    Some(Json::Object(_) as value) => {
      let formula = match json_field(value, "formula") {
        Some(Json::String(text)) => Some(text)
        Some(Json::Null) => None
        _ => return Err(subject_error(what, "has a malformed path formula"))
      }
      let provenance : Array[String] = []
      match json_field(value, "provenance") {
        Some(Json::Array(steps)) =>
          for step in steps {
            match step {
              Json::String(text) if text != "" => provenance.push(text)
              _ =>
                return Err(
                  subject_error(what, "has a malformed path provenance"),
                )
            }
          }
        _ => return Err(subject_error(what, "has no path provenance"))
      }
      // A known premise always has provenance; an unavailable one has none.
      if (formula is None) != (provenance.length() == 0) {
        return Err(
          subject_error(what, "has a path formula and provenance that disagree"),
        )
      }
      Some(PathSubject::new(formula~, provenance~))
    }
    Some(_) => return Err(subject_error(what, "has a malformed path"))
  }
  match (scope, path) {
    (ExactSite, None) =>
      return Err(subject_error(what, "is exact_site but has no path"))
    (AllSites, Some(_)) | (SitePair, Some(_)) =>
      return Err(subject_error(what, "has a path but is not exact_site"))
    _ => ()
  }
  Ok(
    Some(EvidenceSubject::new(scope~, sites~, source_snapshot~, target~, path~)),
  )
}
