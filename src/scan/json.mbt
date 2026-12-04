// The `rille.scan/1` document. It reports the scope, the entries with their
// typed coverage, the deduplicated findings with every occurrence, and the
// derived accounting. It never turns a partial entry into a complete one.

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
fn accounting_json(accounting : @inventory.Accounting) -> Json {
  let m : Map[String, Json] = Map([])
  m["discovered"] = Json::number(accounting.discovered.to_double())
  m["selected"] = Json::number(accounting.selected.to_double())
  m["excluded"] = Json::number(accounting.excluded.to_double())
  m["requested"] = Json::number(accounting.requested.to_double())
  m["complete"] = Json::number(accounting.complete.to_double())
  m["partial"] = Json::number(accounting.partial.to_double())
  m["failed"] = Json::number(accounting.failed.to_double())
  m["not_run"] = Json::number(accounting.not_run.to_double())
  Json::object(m)
}

///|
fn occurrence_json(occurrence : ScanOccurrence) -> Json {
  let m : Map[String, Json] = Map([])
  m["entry"] = Json::string(occurrence.entry.text())
  m["node"] = Json::string(occurrence.node.to_string())
  m["site"] = Json::string(occurrence.site.to_string())
  m["span"] = span_json(occurrence.span)
  Json::object(m)
}

///|
fn finding_json(finding : ScanFinding) -> Json {
  let m : Map[String, Json] = Map([])
  m["rule"] = Json::string(finding.rule_id)
  m["rule_version"] = Json::string(finding.rule_version)
  m["summary"] = Json::string(finding.summary)
  m["evidence"] = Json::string(finding.evidence)
  // The reply lists bare site ids, each once, as it always has; which
  // declaration owns each site is in the dataset, not in this reply.
  let bare : Array[String] = []
  for site in finding.sites {
    let text = site.site.to_string()
    if !bare.contains(text) {
      bare.push(text)
    }
  }
  m["sites"] = Json::array(bare.map(Json::string))
  m["occurrences"] = Json::array(finding.occurrences.map(occurrence_json))
  Json::object(m)
}

///|
/// The exact declaration identity of an entry, structurally. Display text is
/// reported separately and is never parsed back.
fn declaration_json(id : @inventory.DeclarationId) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(id.package_path())
  m["file"] = Json::string(id.file())
  m["kind"] = Json::string(id.kind().name())
  m["owner"] = Json::string(id.owner())
  m["name"] = Json::string(id.name())
  m["start"] = Json::array([
    Json::number(id.start_line().to_double()),
    Json::number(id.start_col().to_double()),
  ])
  Json::object(m)
}

///|
fn entry_json(entry : ScannedEntry) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(entry.id.package_path())
  m["name"] = Json::string(entry.id.name())
  m["entry"] = Json::string(entry.id.text())
  m["declaration"] = declaration_json(entry.id.declaration())
  m["depth"] = Json::number(entry.id.depth().to_double())
  m["file"] = Json::string(entry.declaration.id().file())
  m["status"] = Json::string(entry.status.text())
  m["reasons"] = Json::array(entry.reasons.map(Json::string))
  match entry.graph {
    Some(graph) => m["nodes"] = Json::number(graph.length().to_double())
    None => m["nodes"] = Json::number(0)
  }
  m["findings"] = Json::array(entry.findings.map(finding_json))
  Json::object(m)
}

///|
/// The scan document. `accounting_violations` must be empty; a non-empty
/// value names an internal inconsistency instead of hiding it.
pub fn ScanResult::to_json(self : ScanResult) -> Json {
  let accounting = self.accounting()
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.scan/1")
  m["producer"] = producer_json(self.producer)
  m["module"] = Json::string(self.inventory.module_name())
  m["target"] = Json::string(self.inventory.target())
  m["profile"] = Json::string(self.profile.text())
  m["findings_scope"] = Json::string(self.finding_scope.text())
  m["depth"] = Json::number(self.depth.to_double())
  let scope : Map[String, Json] = Map([])
  scope["packages"] = Json::array(
    self.scope.packages().map(Json::string).collect(),
  )
  scope["files"] = Json::array(self.scope.files().map(Json::string).collect())
  scope["entries"] = Json::array(
    self.scope.entries().map(d => Json::string(d.id().reference())).collect(),
  )
  m["scope"] = Json::object(scope)
  m["entries"] = Json::array(self.entries.map(entry_json))
  m["findings"] = Json::array(self.findings.map(finding_json))
  m["coverage"] = Json::array(
    self.coverage.map(record => {
      let c : Map[String, Json] = Map([])
      c["scope"] = Json::string(record.scope_kind)
      c["dimension"] = Json::string(record.dimension)
      c["id"] = Json::string(record.scope_id)
      c["status"] = Json::string(record.status.text())
      c["reasons"] = Json::array(record.reasons.map(Json::string))
      Json::object(c)
    }),
  )
  m["accounting"] = accounting_json(accounting)
  m["accounting_violations"] = Json::array(
    accounting.violations().map(Json::string),
  )
  Json::object(m)
}
