// A batch of audited entries and the deterministic `rille.audit/1` document
// for it. The document is separate from `rille.graph/1`: the graph keeps its
// own schema, and this one adds the rule runs, statuses, findings and
// failure reasons over a whole batch. A commit that is unknown or dirty is
// preserved as unknown with its reason, never guessed.

///|
/// One entry of a batch: what to draw and audit.
pub(all) struct BatchEntry {
  package_path : String
  entry : String
  depth : Int32
}

///|
pub fn BatchEntry::new(
  package_path~ : String,
  entry~ : String,
  depth~ : Int32,
) -> BatchEntry {
  { package_path, entry, depth, }
}

///|
/// What became of one entry.
pub(all) enum EntryOutcome {
  /// The entry drew, and its rules ran over the drawn graph.
  Run(@graph.Graph, RunReport)
  /// Drawing the entry failed; the reason (a `DrawError` as text).
  Failed(reason~ : String)
}

///|
/// One entry's outcome.
pub struct EntryAudit {
  entry : BatchEntry
  outcome : EntryOutcome
}

///|
pub fn EntryAudit::new(
  entry~ : BatchEntry,
  outcome~ : EntryOutcome,
) -> EntryAudit {
  { entry, outcome, }
}

///|
/// The audited batch: the producer that drew it, the module and target, and
/// every entry in order.
pub struct AuditBatch {
  producer : @graph.Producer
  module_name : String
  target : String
  entries : Array[EntryAudit]
}

///|
pub fn AuditBatch::new(
  producer~ : @graph.Producer,
  module_name~ : String,
  target~ : String,
  entries~ : Array[EntryAudit],
) -> AuditBatch {
  { producer, module_name, target, entries: entries.copy(), }
}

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
fn commit_fields(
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
  commit_fields(producer.commit, "commit", m)
  commit_fields(producer.module_commit, "module_commit", m)
  Json::object(m)
}

///|
fn status_name(status : RuleStatus) -> String {
  match status {
    Complete => "complete"
    Partial => "partial"
    Skipped => "skipped"
  }
}

///|
fn finding_json(graph : @graph.Graph, finding : Finding) -> Json {
  let m : Map[String, Json] = Map([])
  m["summary"] = Json::string(finding.summary())
  m["evidence"] = Json::string(finding.evidence())
  m["sites"] = Json::array(
    finding.sites().map(site => Json::string(site.to_string())).collect(),
  )
  m["occurrences"] = Json::array(
    finding
    .occurrences()
    .map(id => {
      let om : Map[String, Json] = Map([])
      om["id"] = Json::string(id.to_string())
      match graph.node(id) {
        Some(node) => om["span"] = span_json(node.span)
        None => ()
      }
      Json::object(om)
    })
    .collect(),
  )
  Json::object(m)
}

///|
fn execution_json(graph : @graph.Graph, execution : RuleExecution) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(execution.id())
  m["version"] = Json::string(execution.version())
  m["ordinal"] = Json::number(execution.ordinal().to_double())
  let report = execution.report()
  m["status"] = Json::string(status_name(report.status()))
  m["findings"] = Json::array(
    report.findings().map(finding => finding_json(graph, finding)).collect(),
  )
  m["diagnostics"] = Json::array(
    report.diagnostics().map(diagnostic => Json::string(diagnostic)).collect(),
  )
  Json::object(m)
}

///|
fn entry_json(entry : EntryAudit) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(entry.entry.package_path)
  m["entry"] = Json::string(entry.entry.entry)
  m["depth"] = Json::number(entry.entry.depth.to_double())
  match entry.outcome {
    Run(graph, report) => {
      m["result"] = Json::string("ok")
      m["rules"] = Json::array(
        report
        .reports()
        .map(execution => execution_json(graph, execution))
        .collect(),
      )
    }
    Failed(reason~) => {
      m["result"] = Json::string("error")
      m["error"] = Json::string(reason)
    }
  }
  Json::object(m)
}

///|
/// The document `rille audit` prints: schema `rille.audit/1`, the producer,
/// module and target, and one entry per batch entry in order. Entry order,
/// then rule order, then documented finding order are all preserved, so
/// equal batches print equal text.
pub fn AuditBatch::to_json(self : AuditBatch) -> Json {
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.audit/1")
  m["producer"] = producer_json(self.producer)
  m["module"] = Json::string(self.module_name)
  m["target"] = Json::string(self.target)
  m["entries"] = Json::array(self.entries.map(entry_json))
  Json::object(m)
}
