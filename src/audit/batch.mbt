// A batch of audited entries and the deterministic `rille.audit/1` document
// for it. The document is separate from `rille.graph/1`: the graph keeps its
// own schema, and this one adds the rule runs, statuses, findings and
// failure reasons over a whole batch. Git `HEAD` is reported separately from
// worktree cleanliness: the file-only loader records the worktree as
// `Unverified`, never claims to have detected dirt, and an unknown commit is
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
/// The cleanliness of the worktree a snapshot was read from. A known Git
/// `HEAD` does not imply the analyzed files equal that commit's contents.
#derive(Eq, Debug)
pub(all) enum WorktreeState {
  Clean
  Dirty
  Unverified(reason~ : String)
}

///|
/// Where a source snapshot came from: the Git `HEAD` and what is known
/// about the worktree. The file-only loader does not check cleanliness, so
/// it reports `Unverified` even when `HEAD` is known.
#derive(Eq, Debug)
pub(all) struct SourceProvenance {
  head : @graph.Commit
  worktree : WorktreeState
}

///|
pub fn SourceProvenance::new(
  head : @graph.Commit,
  worktree : WorktreeState,
) -> SourceProvenance {
  { head, worktree, }
}

///|
/// What became of one entry.
pub(all) enum EntryOutcome {
  /// The entry drew, and its rules ran over the drawn subject.
  Run(Subject, RunReport)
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
/// The audited batch: the producer that drew it, the source provenance, the
/// module and target, and every entry in order. Fields are private; the
/// entries are exposed by read-only iteration.
pub struct AuditBatch {
  priv producer : @graph.Producer
  priv provenance : SourceProvenance
  priv module_name : String
  priv target : String
  priv entries : Array[EntryAudit]
}

///|
pub fn AuditBatch::new(
  producer~ : @graph.Producer,
  provenance~ : SourceProvenance,
  module_name~ : String,
  target~ : String,
  entries~ : Array[EntryAudit],
) -> AuditBatch {
  { producer, provenance, module_name, target, entries: entries.copy(), }
}

///|
/// The batch's entries, in order.
pub fn AuditBatch::entries(self : AuditBatch) -> Iter[EntryAudit] {
  self.entries.iter()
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
/// The first mismatch between a subject's graph and the batch/entry it is
/// paired with, or `None` when they are consistent.
fn batch_mismatch(
  entry : BatchEntry,
  subject : Subject,
  batch : AuditBatch,
) -> String? {
  let graph = subject.graph()
  let producer = subject.producer()
  if producer != batch.producer {
    return Some("producer does not match the batch")
  }
  if graph.module_name != batch.module_name {
    return Some("module does not match the batch")
  }
  if graph.target != batch.target {
    return Some("target does not match the batch")
  }
  let full = if entry.package_path == "" {
    batch.module_name
  } else {
    batch.module_name + "/" + entry.package_path
  }
  if graph.package_path != full {
    return Some("package does not match the entry")
  }
  if graph.entry != entry.entry {
    return Some("entry does not match the batch entry")
  }
  if graph.depth != entry.depth {
    return Some("depth does not match the batch entry")
  }
  if batch.provenance.head != producer.module_commit {
    return Some("provenance HEAD does not match the producer")
  }
  None
}

///|
fn entry_json(entry : EntryAudit, batch : AuditBatch) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(entry.entry.package_path)
  m["entry"] = Json::string(entry.entry.entry)
  m["depth"] = Json::number(entry.entry.depth.to_double())
  match entry.outcome {
    Run(subject, report) => {
      let mismatch = batch_mismatch(entry.entry, subject, batch)
      if mismatch is Some(message) {
        m["result"] = Json::string("error")
        m["error"] = Json::string(message)
      } else if report.snapshot == subject.snapshot {
        m["result"] = Json::string("ok")
        m["rules"] = Json::array(
          report
          .reports()
          .map(execution => execution_json(subject.graph(), execution))
          .collect(),
        )
      } else {
        m["result"] = Json::string("error")
        m["error"] = Json::string(
          "report does not belong to this graph snapshot",
        )
      }
    }
    Failed(reason~) => {
      m["result"] = Json::string("error")
      m["error"] = Json::string(reason)
    }
  }
  Json::object(m)
}

///|
fn provenance_json(provenance : SourceProvenance) -> Json {
  let m : Map[String, Json] = Map([])
  let head : Map[String, Json] = Map([])
  commit_fields(provenance.head, "commit", head)
  m["head"] = Json::object(head)
  m["worktree"] = match provenance.worktree {
    Clean => Json::object(Map([("kind", Json::string("clean"))]))
    Dirty => Json::object(Map([("kind", Json::string("dirty"))]))
    Unverified(reason~) =>
      Json::object(
        Map([
          ("kind", Json::string("unverified")),
          ("reason", Json::string(reason)),
        ]),
      )
  }
  Json::object(m)
}

///|
/// The document `rille audit` prints: schema `rille.audit/1`, the producer,
/// source provenance, module and target, and one entry per batch entry in
/// order. Entry order, then rule order, then documented finding order are
/// all preserved, so equal batches print equal text.
pub fn AuditBatch::to_json(self : AuditBatch) -> Json {
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.audit/1")
  m["producer"] = producer_json(self.producer)
  m["source_provenance"] = provenance_json(self.provenance)
  m["module"] = Json::string(self.module_name)
  m["target"] = Json::string(self.target)
  m["entries"] = Json::array(self.entries.map(entry => entry_json(entry, self)))
  Json::object(m)
}
