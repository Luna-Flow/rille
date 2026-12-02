// Rules over a subject: an ordered sequence of deterministic checks, each
// returning a report (complete, partial or skipped) with findings and
// diagnostics. A finding records a structural observation — never a proof of
// equivalence or a rewrite verdict. `RuleSet` is a monoid under ordered
// concatenation: `empty` is the unit, `combine` is associative and preserves
// duplicate rules, every report and per-rule failure.

///|
/// A finding could not be made from its anchors.
pub suberror FindingError {
  /// No anchors were given: a finding names at least one node.
  EmptyAnchors
  /// An anchor is not a node of the subject's graph.
  InvalidAnchor
}

///|
pub impl Show for FindingError with fn output(self, logger) {
  match self {
    EmptyAnchors => logger.write_string("a finding needs at least one anchor")
    InvalidAnchor =>
      logger.write_string("an anchor is not a node of the subject's graph")
  }
}

///|
/// The state of a rule report.
#derive(Eq, Debug)
pub(all) enum RuleStatus {
  /// The rule checked everything it claims to and produced its findings.
  Complete
  /// The rule produced findings but could not check some part; the
  /// diagnostics say what.
  Partial
  /// The rule did not run; the diagnostics say why.
  Skipped
}

///|
/// The structural identity of one node: id, site, kind, span and ordered
/// edges. `kind` is defensively copied so the snapshot does not alias the
/// graph's mutable resolution payloads.
#derive(Eq)
priv struct NodeIdentity {
  id : @graph.NodeId
  site : @graph.SiteId
  kind : @graph.NodeKind
  span : @source.Span
  edges : Array[@graph.Edge]
}

///|
/// The structural identity of a producer.
#derive(Eq)
priv struct ProducerIdentity {
  name : String
  version : String
  commit : @graph.Commit
  module_commit : @graph.Commit
}

///|
/// The identity of a graph snapshot together with its producer, by exact
/// structural equality over graph metadata, nodes (id, site, kind, span and
/// ordered edges) and producer identity. The `rille.graph/1` serialization
/// is lossy (Ambiguous keeps only a start position and drops its name; FnKey
/// texts can collide), so it is never used here. It is computed once per
/// subject and shared by its findings. A bare `NodeId` is graph-local and
/// does not prove origin, so findings are matched by this key, never by node
/// membership alone.
#derive(Eq)
priv struct SnapshotKey {
  module_name : String
  package_path : String
  entry : String
  depth : Int32
  target : String
  nodes : Array[NodeIdentity]
  producer : ProducerIdentity
}

///|
fn snapshot_key(
  graph : @graph.Graph,
  producer : @graph.Producer,
) -> SnapshotKey {
  {
    module_name: graph.module_name,
    package_path: graph.package_path,
    entry: graph.entry,
    depth: graph.depth,
    target: graph.target,
    nodes: graph
    .nodes()
    .map(node => {
      id: node.id,
      site: node.site,
      kind: node.kind.copy(),
      span: node.span,
      edges: node.edges().collect(),
    })
    .collect(),
    producer: {
      name: producer.name,
      version: producer.version,
      commit: producer.commit,
      module_commit: producer.module_commit,
    },
  }
}

///|
/// A rule's input: a graph, the producer that drew it, and the graph's
/// index. The graph is an immutable snapshot; the index and the snapshot
/// identity are built once.
pub struct Subject {
  priv graph : @graph.Graph
  priv producer : @graph.Producer
  priv index : @query.GraphIndex
  priv snapshot : SnapshotKey
}

///|
pub fn Subject::new(
  graph : @graph.Graph,
  producer : @graph.Producer,
) -> Subject {
  {
    graph,
    producer,
    index: @query.GraphIndex::new(graph),
    snapshot: snapshot_key(graph, producer),
  }
}

///|
/// The graph the subject was made from. Not in the first API sketch but
/// rules and `Finding::new` need the owning graph to derive sites.
pub fn Subject::graph(self : Subject) -> @graph.Graph {
  self.graph
}

///|
/// The subject's index.
pub fn Subject::index(self : Subject) -> @query.GraphIndex {
  self.index
}

///|
/// The producer that drew the subject's graph.
pub fn Subject::producer(self : Subject) -> @graph.Producer {
  self.producer
}

///|
/// A structural observation on a subject: the nodes it points to (its
/// occurrences), the distinct sites they belong to (derived, in first
/// appearance order), a one-line summary and the evidence behind it.
pub struct Finding {
  priv snapshot : SnapshotKey
  priv sites : Array[@graph.SiteId]
  priv occurrences : Array[@graph.NodeId]
  priv summary : String
  priv evidence : String
}

///|
/// Makes a finding from graph-local node anchors. The anchors must be
/// non-empty and every one must be a node of the subject's graph; the sites
/// are derived from the owning graph, never guessed. The finding remembers
/// the subject's snapshot identity.
pub fn Finding::new(
  subject : Subject,
  anchors~ : Array[@graph.NodeId],
  summary~ : String,
  evidence~ : String,
) -> Finding raise FindingError {
  guard anchors.length() > 0 else { raise EmptyAnchors }
  let graph = subject.graph()
  let sites : Array[@graph.SiteId] = []
  for anchor in anchors {
    guard graph.node(anchor) is Some(node) else { raise InvalidAnchor }
    if !sites.contains(node.site) {
      sites.push(node.site)
    }
  }
  {
    snapshot: subject.snapshot,
    sites,
    occurrences: anchors.copy(),
    summary,
    evidence,
  }
}

///|
/// Whether the finding was made from the subject's snapshot.
fn Finding::belongs_to(self : Finding, subject : Subject) -> Bool {
  self.snapshot == subject.snapshot
}

///|
/// The distinct sites of the finding, in first appearance order.
pub fn Finding::sites(self : Finding) -> Iter[@graph.SiteId] {
  self.sites.iter()
}

///|
/// The anchors of the finding, as the rule gave them.
pub fn Finding::occurrences(self : Finding) -> Iter[@graph.NodeId] {
  self.occurrences.iter()
}

///|
/// The one-line summary of the finding.
pub fn Finding::summary(self : Finding) -> String {
  self.summary
}

///|
/// The evidence behind the finding.
pub fn Finding::evidence(self : Finding) -> String {
  self.evidence
}

///|
/// A rule: a name, a version (recording its normalization and threshold
/// semantics), and a deterministic check over a subject. The type does not
/// enforce purity; determinism is the rule author's contract, checked by
/// tests.
pub struct Rule {
  priv id : String
  priv version : String
  priv check : (Subject) -> RuleReport
}

///|
pub fn Rule::new(
  id~ : String,
  version~ : String,
  check~ : (Subject) -> RuleReport,
) -> Rule {
  { id, version, check, }
}

///|
pub fn Rule::id(self : Rule) -> String {
  self.id
}

///|
pub fn Rule::version(self : Rule) -> String {
  self.version
}

///|
/// A report of one rule over one subject: its status, findings and
/// diagnostics. Constructors cover the three states; the runner never
/// assigns these fields from user text.
pub struct RuleReport {
  priv status : RuleStatus
  priv findings : Array[Finding]
  priv diagnostics : Array[String]
}

///|
/// A complete report: the rule checked everything it claims to.
pub fn RuleReport::complete(findings : Array[Finding]) -> RuleReport {
  { status: Complete, findings: findings.copy(), diagnostics: [], }
}

///|
/// A partial report: findings, with diagnostics for what was not checked.
pub fn RuleReport::partial(
  findings : Array[Finding],
  diagnostics : Array[String],
) -> RuleReport {
  {
    status: Partial,
    findings: findings.copy(),
    diagnostics: diagnostics.copy(),
  }
}

///|
/// A skipped report: the rule did not run.
pub fn RuleReport::skipped(diagnostics : Array[String]) -> RuleReport {
  { status: Skipped, findings: [], diagnostics: diagnostics.copy(), }
}

///|
pub fn RuleReport::status(self : RuleReport) -> RuleStatus {
  self.status
}

///|
pub fn RuleReport::findings(self : RuleReport) -> Iter[Finding] {
  self.findings.iter()
}

///|
pub fn RuleReport::diagnostics(self : RuleReport) -> Iter[String] {
  self.diagnostics.iter()
}

///|
/// An ordered sequence of rules. `empty` is the unit of `combine`; `combine`
/// is concatenation, so it is associative and preserves duplicate rules and
/// their order.
pub struct RuleSet {
  priv rules : Array[Rule]
}

///|
pub fn RuleSet::empty() -> RuleSet {
  { rules: [], }
}

///|
pub fn RuleSet::singleton(rule : Rule) -> RuleSet {
  { rules: [rule], }
}

///|
/// The ordered concatenation of two rule sets.
pub fn RuleSet::combine(self : RuleSet, other : RuleSet) -> RuleSet {
  let rules = self.rules.copy()
  for rule in other.rules {
    rules.push(rule)
  }
  { rules, }
}

///|
/// One run of a rule over a subject: its authoritative id, version, ordinal
/// (its position in the run, from 1) and report.
pub struct RuleExecution {
  priv id : String
  priv version : String
  priv ordinal : Int32
  priv report : RuleReport
}

///|
pub fn RuleExecution::id(self : RuleExecution) -> String {
  self.id
}

///|
pub fn RuleExecution::version(self : RuleExecution) -> String {
  self.version
}

///|
pub fn RuleExecution::ordinal(self : RuleExecution) -> Int32 {
  self.ordinal
}

///|
pub fn RuleExecution::report(self : RuleExecution) -> RuleReport {
  self.report
}

///|
/// The result of running a rule set over a subject: one execution per rule,
/// in order, duplicates preserved, plus the snapshot identity of the subject
/// it analyzed.
pub struct RunReport {
  priv snapshot : SnapshotKey
  priv executions : Array[RuleExecution]
}

///|
pub fn RunReport::reports(self : RunReport) -> Iter[RuleExecution] {
  self.executions.iter()
}

///|
/// Validates a report against the subject: findings made for a different
/// snapshot are dropped and diagnosed, so a foreign finding never silently
/// disappears inside a `Complete` report. Valid findings and every other
/// execution are preserved.
fn validate_report(subject : Subject, report : RuleReport) -> RuleReport {
  let findings : Array[Finding] = []
  let diagnostics = report.diagnostics().collect()
  let mut invalid = false
  for finding in report.findings() {
    if finding.belongs_to(subject) {
      findings.push(finding)
    } else {
      invalid = true
      diagnostics.push("finding belongs to a different graph snapshot")
    }
  }
  if invalid {
    RuleReport::partial(findings, diagnostics)
  } else {
    report
  }
}

///|
/// Runs every rule over the subject, in order, validates each report's
/// findings against the subject's snapshot, and keeps every execution.
pub fn RuleSet::run(self : RuleSet, subject : Subject) -> RunReport {
  let executions = []
  for rule in self.rules {
    let report = validate_report(subject, (rule.check)(subject))
    executions.push({
      id: rule.id(),
      version: rule.version(),
      ordinal: executions.length() + 1,
      report,
    })
  }
  { snapshot: subject.snapshot, executions, }
}
