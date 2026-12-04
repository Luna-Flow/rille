// The on-disk form of the dataset: `manifest.json`, JSONL records, a
// statistics document, and one evidence file per candidate and one graph
// file per entry. Every path is relative to the dataset directory; writing
// is the executable boundary's job.

///|
fn span_json(span : @source.Span) -> Json {
  let m : Map[String, Json] = Map([])
  m["file"] = Json::string(span.file)
  m["start"] = [
    Json::number(span.start_line.to_double()),
    Json::number(span.start_col.to_double()),
  ]
  m["end"] = [
    Json::number(span.end_line.to_double()),
    Json::number(span.end_col.to_double()),
  ]
  Json::object(m)
}

///|
fn commit_json(
  commit : @graph.Commit,
  key : String,
  m : Map[String, Json],
) -> Unit {
  match commit {
    Known(hash) => m[key] = Json::string(hash)
    Unknown(reason~) => {
      m[key] = Json::null()
      m[key + "_unknown"] = Json::string(reason)
    }
  }
}

///|
fn producer_json(producer : @graph.Producer) -> Json {
  let m : Map[String, Json] = Map([])
  m["name"] = Json::string(producer.name)
  m["version"] = Json::string(producer.version)
  commit_json(producer.commit, "commit", m)
  commit_json(producer.module_commit, "module_commit", m)
  Json::object(m)
}

///|
fn snapshot_json(snapshot : SourceSnapshot) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(snapshot.id())
  m["module"] = Json::string(snapshot.module_name)
  m["target"] = Json::string(snapshot.target)
  m["digest"] = Json::string(snapshot.digest)
  commit_json(snapshot.module_commit, "module_commit", m)
  Json::object(m)
}

///|
fn site_json(site : SiteRef) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(site.function_package)
  m["function"] = Json::string(site.function_name)
  m["path"] = Json::string(site.path)
  m["site"] = Json::string(site.text())
  match site.declaration {
    Some(declaration) =>
      m["declaration"] = Json::string(declaration.reference())
    None => m["declaration"] = Json::null()
  }
  match site.unresolved {
    Some(occurrence) => m["unresolved_occurrence"] = unresolved_json(occurrence)
    None => ()
  }
  Json::object(m)
}

///|
/// The exact declaration identity of an entry, structurally. It is the same
/// data `DeclarationId` compares, never a display reference.
fn declaration_id_json(declaration : @inventory.DeclarationId) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(declaration.package_path())
  m["file"] = Json::string(declaration.file())
  m["kind"] = Json::string(declaration.kind().name())
  m["owner"] = Json::string(declaration.owner())
  m["name"] = Json::string(declaration.name())
  m["start"] = Json::array([
    Json::number(declaration.start_line().to_double()),
    Json::number(declaration.start_col().to_double()),
  ])
  Json::object(m)
}

///|
fn entry_ref_json(entry : EntryRef) -> Json {
  let m : Map[String, Json] = Map([])
  m["entry_id"] = Json::string(entry.serialized_id())
  m["declaration"] = declaration_id_json(entry.declaration())
  m["depth"] = Json::number(entry.depth().to_double())
  m["display"] = Json::string(entry.text())
  Json::object(m)
}

///|
fn occurrence_json(occurrence : OccurrenceRef) -> Json {
  let m : Map[String, Json] = Map([])
  m["entry"] = entry_ref_json(occurrence.entry)
  m["node"] = Json::string(occurrence.node)
  m["site"] = site_json(occurrence.site)
  m["span"] = span_json(occurrence.span)
  Json::object(m)
}

///|
fn judgment_json(judgment : Judgment) -> Json {
  let m : Map[String, Json] = Map([])
  m["judgment"] = Json::string(judgment.text())
  match judgment {
    Proven(verification~) => m["verification"] = Json::string(verification)
    Refuted(counterexample~, reason~) => {
      m["reason"] = Json::string(reason)
      m["counterexample"] = Json::array(
        counterexample.map(pair => {
          let c : Map[String, Json] = Map([])
          c["variable"] = Json::string(pair.0)
          c["value"] = Json::boolean(pair.1)
          Json::object(c)
        }),
      )
    }
    Unknown(reason~) => m["reason"] = Json::string(reason)
  }
  Json::object(m)
}

///|
fn model_json(model : ModelRef) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(model.id)
  m["kind"] = Json::string(model.kind)
  m["assumptions"] = Json::array(model.assumptions.map(Json::string))
  m["domain"] = Json::array(model.domain.map(Json::string))
  Json::object(m)
}

///|
/// The occurrence a site of unknown owner was observed at.
fn unresolved_json(occurrence : (String, String)) -> Json {
  Json::object(
    Map([
      ("entry_id", Json::string(occurrence.0)),
      ("node", Json::string(occurrence.1)),
    ]),
  )
}

///|
/// Reads `unresolved_occurrence` back strictly: absent is `Ok(None)`; present,
/// it must be an object of exactly a string `entry_id` and a string `node`.
fn decode_unresolved(site : Json) -> Result[(String, String)?, Unit] {
  match site {
    Json::Object(map) =>
      match map.get("unresolved_occurrence") {
        None => Ok(None)
        Some(Json::Object(o)) if o.length() == 2 =>
          match (o.get("entry_id"), o.get("node")) {
            (Some(Json::String(entry)), Some(Json::String(node))) =>
              Ok(Some((entry, node)))
            _ => Err(())
          }
        Some(_) => Err(())
      }
    _ => Ok(None)
  }
}

///|
/// One subject site: the candidate's structural site and its exact
/// declaration identity, structurally.
fn subject_site_json(site : SiteRef) -> Json {
  let m : Map[String, Json] = Map([])
  m["site"] = Json::string(site.text())
  m["package"] = Json::string(site.function_package)
  m["function"] = Json::string(site.function_name)
  m["path"] = Json::string(site.path)
  // Structured, not the canonical text: a file path with a space or a colon
  // does not round-trip through text, while these fields always do.
  match site.declaration {
    Some(declaration) => m["declaration"] = declaration_id_json(declaration)
    None => m["declaration"] = Json::null()
  }
  match site.unresolved {
    Some(occurrence) => m["unresolved_occurrence"] = unresolved_json(occurrence)
    None => ()
  }
  Json::object(m)
}

///|
/// The typed subject of an evidence record, versioned by its own schema.
pub fn EvidenceSubject::to_json(self : EvidenceSubject) -> Json {
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string(evidence_subject_schema)
  m["scope"] = Json::string(self.scope.text())
  m["sites"] = Json::array(self.sites.map(subject_site_json))
  m["source_snapshot"] = Json::string(self.source_snapshot)
  m["target"] = Json::string(self.target)
  match self.path {
    None => ()
    Some(path) => {
      let p : Map[String, Json] = Map([])
      match path.formula {
        Some(formula) => p["formula"] = Json::string(formula)
        None => p["formula"] = Json::null()
      }
      p["provenance"] = Json::array(path.provenance.map(Json::string))
      m["path"] = Json::object(p)
    }
  }
  Json::object(m)
}

///|
/// One evidence record. `necessary` is explicit; an empty obligation set is
/// never turned into a proof.
pub fn EvidenceRecord::to_json(self : EvidenceRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(self.id.text())
  m["candidate"] = Json::string(self.candidate.text())
  m["dataset"] = Json::string(self.dataset)
  m["proposition"] = Json::string(self.proposition)
  m["judgment"] = judgment_json(self.judgment)
  match self.model {
    Some(model) => m["model"] = model_json(model)
    None => m["model"] = Json::null()
  }
  m["assumptions"] = Json::array(self.assumptions.map(Json::string))
  m["verification_method"] = Json::string(self.verification_method)
  m["necessary"] = Json::boolean(self.necessary)
  m["details"] = Json::string(self.details)
  // Additive: a record without a typed subject keeps the 0.0.4 shape.
  match self.subject {
    Some(subject) => m["subject"] = subject.to_json()
    None => ()
  }
  Json::object(m)
}

///|
fn benefit_json(benefit : Benefit) -> Json {
  let m : Map[String, Json] = Map([])
  match benefit {
    OccurrenceCount(count~) => {
      m["kind"] = Json::string("occurrence_count")
      m["count"] = Json::number(count.to_double())
    }
    Unknown(reason~) => {
      m["kind"] = Json::string("unknown")
      m["reason"] = Json::string(reason)
    }
  }
  Json::object(m)
}

///|
/// The stable sort key of a candidate: rule, first site's package/file/line,
/// then the candidate id. It is data, not a confidence ranking.
pub fn Candidate::sort_key(self : Candidate) -> String {
  let first = if self.sites.length() > 0 {
    let site = self.sites[0]
    site.function_package + ":" + site.function_name
  } else {
    ""
  }
  self.rule.id + "|" + first + "|" + self.id.text()
}

///|
/// The candidate as a queryable JSON record. Evidence records are separate
/// files, so listing candidates stays bounded.
pub fn Candidate::to_json(self : Candidate) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(self.id.text())
  m["snapshot"] = Json::string(self.id.snapshot)
  m["sort_key"] = Json::string(self.sort_key())
  m["rule"] = Json::string(self.rule.id)
  m["rule_version"] = Json::string(self.rule.version)
  m["summary"] = Json::string(self.summary)
  m["evidence"] = Json::string(self.evidence)
  m["sites"] = Json::array(self.sites.map(site_json))
  m["site_packages"] = Json::array(
    self.sites.map(s => Json::string(s.function_package)),
  )
  m["site_files"] = Json::array(
    self.occurrences.map(o => Json::string(o.span.file)),
  )
  m["occurrences"] = Json::array(self.occurrences.map(occurrence_json))
  m["evidence_ids"] = Json::array(
    self.evidence_records.map(e => Json::string(e.id.text())),
  )
  // `correctness` is not duplicated: obligation status and transformation
  // correctness are different questions.
  m["obligation_status"] = judgment_json(self.correctness)
  match self.transformation {
    Some(transformation) => m["transformation"] = Json::string(transformation)
    None => m["transformation"] = Json::null()
  }
  m["transformation_correctness"] = judgment_json(
    self.transformation_correctness,
  )
  m["benefit"] = benefit_json(self.benefit)
  Json::object(m)
}

///|
fn file_json(file : @inventory.InventoryFile) -> Json {
  let m : Map[String, Json] = Map([])
  m["kind"] = Json::string("file")
  m["path"] = Json::string(file.path)
  m["package"] = Json::string(file.package_path)
  m["selected"] = Json::boolean(file.selected)
  m["readable"] = Json::boolean(file.readable)
  m["digest"] = Json::string(file.digest)
  match file.exclusion {
    Some(reason) => m["excluded"] = Json::string(reason.text())
    None => ()
  }
  m["declarations"] = Json::array(
    file.declarations.map(id => Json::string(id.reference())),
  )
  Json::object(m)
}

///|
pub fn EntryRecord::to_json(self : EntryRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["entry"] = entry_ref_json(self.id)
  m["file"] = Json::string(self.file)
  m["status"] = Json::string(self.status.text())
  m["reasons"] = Json::array(self.reasons.map(Json::string))
  match self.graph {
    Some(graph) => {
      m["nodes"] = Json::number(graph.length().to_double())
      match self.graph_ref {
        Some(reference) =>
          m["graph"] = Json::string("graphs/" + reference + ".json")
        None => ()
      }
    }
    None => m["nodes"] = Json::number(0)
  }
  if self.stages.length() > 0 {
    let stages : Map[String, Json] = Map([])
    for stage in self.stages {
      stages[stage.dimension] = Json::object(
        Map([
          ("status", Json::string(stage.status.text())),
          ("reasons", Json::array(stage.reasons.map(Json::string))),
        ]),
      )
    }
    m["stages"] = Json::object(stages)
  }
  Json::object(m)
}

///|
fn diagnostic_json(diagnostic : DiagnosticRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["kind"] = Json::string(diagnostic.kind)
  m["package"] = Json::string(diagnostic.package_path)
  match diagnostic.file {
    Some(file) => m["file"] = Json::string(file)
    None => ()
  }
  m["message"] = Json::string(diagnostic.message)
  Json::object(m)
}

///|
fn statistics_json(statistics : Statistics) -> Json {
  let m : Map[String, Json] = Map([])
  m["entries_total"] = Json::number(statistics.entries_total.to_double())
  m["entries_complete"] = Json::number(statistics.entries_complete.to_double())
  m["entries_partial"] = Json::number(statistics.entries_partial.to_double())
  m["entries_failed"] = Json::number(statistics.entries_failed.to_double())
  m["entries_not_run"] = Json::number(statistics.entries_not_run.to_double())
  m["raw_candidates"] = Json::number(statistics.raw_candidates.to_double())
  m["deduplicated_candidates"] = Json::number(
    statistics.deduplicated_candidates.to_double(),
  )
  m["candidates_proven"] = Json::number(
    statistics.candidates_proven.to_double(),
  )
  m["candidates_refuted"] = Json::number(
    statistics.candidates_refuted.to_double(),
  )
  m["candidates_unknown"] = Json::number(
    statistics.candidates_unknown.to_double(),
  )
  m["evidence_proven"] = Json::number(statistics.evidence_proven.to_double())
  m["evidence_refuted"] = Json::number(statistics.evidence_refuted.to_double())
  m["evidence_unknown"] = Json::number(statistics.evidence_unknown.to_double())
  m["evidence_necessary"] = Json::number(
    statistics.evidence_necessary.to_double(),
  )
  m["by_rule"] = Json::array(
    statistics.by_rule.map(pair => {
      let r : Map[String, Json] = Map([])
      r["rule"] = Json::string(pair.0)
      r["count"] = Json::number(pair.1.to_double())
      Json::object(r)
    }),
  )
  m["by_package"] = Json::array(
    statistics.by_package.map(pair => {
      let r : Map[String, Json] = Map([])
      r["package"] = Json::string(pair.0)
      r["count"] = Json::number(pair.1.to_double())
      Json::object(r)
    }),
  )
  Json::object(m)
}

///|
/// The manifest: schema, producer, snapshot, compatibility and record counts.
pub fn Dataset::configuration_json(self : Dataset) -> Json {
  let configuration : Map[String, Json] = Map([])
  configuration["id"] = Json::string(self.configuration.id())
  configuration["schema"] = Json::string(self.configuration.schema)
  configuration["analyzer_version"] = Json::string(
    self.configuration.analyzer_version,
  )
  match self.configuration.analyzer_commit {
    Known(hash) => configuration["analyzer_commit"] = Json::string(hash)
    Unknown(reason~) => {
      configuration["analyzer_commit"] = Json::null()
      configuration["analyzer_commit_unknown"] = Json::string(reason)
    }
  }
  configuration["target"] = Json::string(self.configuration.target)
  configuration["profile"] = Json::string(self.configuration.profile)
  configuration["finding_scope"] = Json::string(
    self.configuration.finding_scope,
  )
  configuration["depth"] = Json::number(self.configuration.depth.to_double())
  configuration["rules"] = Json::array(
    self.configuration.rules.map(rule => {
      Json::object(
        Map([
          ("id", Json::string(rule.id)),
          ("version", Json::string(rule.version)),
        ]),
      )
    }),
  )
  let semantic : Map[String, Json] = Map([])
  semantic["version"] = Json::string(self.configuration.semantic_model_version)
  semantic["max_variables"] = Json::number(
    self.configuration.semantic_max_variables.to_double(),
  )
  semantic["evaluation_budget"] = Json::number(
    self.configuration.semantic_evaluation_budget.to_double(),
  )
  configuration["semantic_model"] = Json::object(semantic)
  configuration["scope"] = Json::object(
    Map([
      (
        "packages",
        Json::array(self.configuration.scope_packages.map(Json::string)),
      ),
      ("files", Json::array(self.configuration.scope_files.map(Json::string))),
      (
        "entries",
        Json::array(self.configuration.scope_entries.map(Json::string)),
      ),
    ]),
  )
  configuration["declarations"] = Json::array(
    self.configuration.scope_declarations.map(declaration_id_json),
  )
  Json::object(configuration)
}

///|
pub fn Dataset::manifest_json(
  self : Dataset,
  refs : Array[ArtifactRef],
) -> Json {
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.analysis/2")
  m["analysis_key"] = Json::string(self.analysis_key)
  m["dataset_id"] = Json::string(self.dataset_id)
  m["source_snapshot_id"] = Json::string(self.snapshot.id())
  m["producer"] = producer_json(self.producer)
  m["snapshot"] = snapshot_json(self.snapshot)
  m["source_inputs"] = self.snapshot_inputs.to_json()
  m["analysis_configuration"] = self.configuration_json()
  m["profile"] = Json::string(self.profile)
  m["findings_scope"] = Json::string(self.finding_scope)
  m["compatibility"] = Json::array([
    Json::string("rille.graph/1"),
    Json::string("rille.audit/1"),
  ])
  m["artifacts"] = Json::array(sorted_refs(refs).map(item => item.to_json()))
  let counts : Map[String, Json] = Map([])
  counts["files"] = Json::number(
    self.inventory.file_list().length().to_double(),
  )
  counts["entries"] = Json::number(self.entries.length().to_double())
  counts["candidates"] = Json::number(self.candidates.length().to_double())
  counts["diagnostics"] = Json::number(self.diagnostics.length().to_double())
  let mut evidence_count = 0
  for candidate in self.candidates {
    evidence_count += candidate.evidence_records.length()
  }
  counts["evidence_records"] = Json::number(evidence_count.to_double())
  m["record_counts"] = Json::object(counts)
  m["statistics"] = statistics_json(self.statistics)
  m["completion_status"] = Json::string(
    if self.completion_complete {
      "complete"
    } else {
      "partial"
    },
  )
  Json::object(m)
}

///|
fn jsonl_line(json : Json) -> String {
  json.stringify() + "\n"
}

///|
/// The kind and owner of a payload path. Every path here is generated by
/// this writer; a user never supplies one.
fn artifact_kind(path : String) -> String {
  if path == "inventory.jsonl" ||
    path == "entries.jsonl" ||
    path == "candidates.jsonl" ||
    path == "diagnostics.jsonl" {
    return path.clamped_view(end=path.length() - 6).to_owned()
  }
  if path == "statistics.json" {
    return "statistics"
  }
  if path.has_prefix("evidence/") {
    return "evidence"
  }
  if path.has_prefix("graphs/") {
    return "graph"
  }
  "unknown"
}

///|
/// The payload artifacts of the dataset in a deterministic order. The
/// manifest is not one of them: it is derived from them.
pub fn Dataset::payloads(self : Dataset) -> Array[(String, String)] {
  let files : Array[(String, String)] = []
  let inventory = StringBuilder()
  for file in self.inventory.file_list() {
    inventory.write_string(jsonl_line(file_json(file)))
  }
  files.push(("inventory.jsonl", inventory.to_string()))
  let entries = StringBuilder()
  for entry in self.entries {
    entries.write_string(jsonl_line(entry.to_json()))
  }
  files.push(("entries.jsonl", entries.to_string()))
  let candidates = StringBuilder()
  for candidate in self.candidates {
    candidates.write_string(jsonl_line(candidate.to_json()))
  }
  files.push(("candidates.jsonl", candidates.to_string()))
  let diagnostics = StringBuilder()
  for diagnostic in self.diagnostics {
    diagnostics.write_string(jsonl_line(diagnostic_json(diagnostic)))
  }
  files.push(("diagnostics.jsonl", diagnostics.to_string()))
  files.push(
    (
      "statistics.json",
      statistics_json(self.statistics).stringify(indent=2) + "\n",
    ),
  )
  // One evidence file per candidate, including an empty one: a missing file
  // and an empty record set are different states.
  for candidate in self.candidates {
    let evidence = StringBuilder()
    for record in candidate.evidence_records {
      evidence.write_string(jsonl_line(record.to_json()))
    }
    files.push(
      ("evidence/" + candidate.id.digest + ".jsonl", evidence.to_string()),
    )
  }
  for entry in self.entries {
    match entry.graph_ref {
      Some(reference) =>
        match entry.graph {
          Some(graph) =>
            files.push(
              (
                "graphs/" + reference + ".json",
                graph.document(self.producer).stringify(indent=2) + "\n",
              ),
            )
          None => ()
        }
      None => ()
    }
  }
  files
}

///|
/// The artifact references of these payloads. Graph owners are the exact
/// serialized entry identity.
fn Dataset::refs_of(
  self : Dataset,
  files : Array[(String, String)],
) -> Array[ArtifactRef] {
  let owners : Map[String, String] = Map([])
  for entry in self.entries {
    match entry.graph_ref {
      Some(reference) => owners[reference] = entry.id.serialized_id()
      None => ()
    }
  }
  let refs : Array[ArtifactRef] = []
  for pair in files {
    let (path, text) = pair
    let kind = artifact_kind(path)
    let owner = if kind == "evidence" {
      Some(
        "cand-" + path.clamped_view(start=9, end=path.length() - 6).to_owned(),
      )
    } else if kind == "graph" {
      owners.get(path.clamped_view(start=7, end=path.length() - 5).to_owned())
    } else {
      None
    }
    let records = if path.has_suffix(".jsonl") {
      Some(jsonl_record_count(text))
    } else {
      None
    }
    refs.push(ArtifactRef::new(path~, kind~, owner~, content=text, records~))
  }
  refs
}

///|
/// The artifact references of the current payloads, without writing anything.
pub fn Dataset::artifact_refs(self : Dataset) -> Array[ArtifactRef] {
  self.refs_of(self.payloads())
}

///|
/// Every file of the dataset, relative path to text, with the manifest
/// last: an interrupted write cannot leave a valid-looking dataset.
/// Writing them is the executable's job; nothing here touches the file
/// system.
pub fn Dataset::files(self : Dataset) -> Array[(String, String)] {
  let payloads = self.payloads()
  let refs = self.refs_of(payloads)
  let revision = dataset_revision(self.analysis_key, refs)
  self.dataset_id = revision
  let manifest = self.manifest_json(refs).stringify(indent=2) + "\n"
  let out = payloads.copy()
  out.push(("manifest.json", manifest))
  out
}

///|
/// A complete in-memory document, used for stdout-only evidence scans.
/// Persistent output uses the file layout instead.
pub fn Dataset::document(self : Dataset) -> Json {
  let payloads = self.payloads()
  let refs = self.refs_of(payloads)
  self.dataset_id = dataset_revision(self.analysis_key, refs)
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.analysis/2")
  m["manifest"] = self.manifest_json(refs)
  m["candidates"] = Json::array(self.candidates.map(c => c.to_json()))
  let evidence : Array[Json] = []
  for candidate in self.candidates {
    for record in candidate.evidence_records {
      evidence.push(record.to_json())
    }
  }
  m["evidence"] = Json::array(evidence)
  Json::object(m)
}
