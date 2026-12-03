// The persistent analysis dataset (`rille.analysis/1`): a source snapshot,
// declarations, entries, deduplicated candidates, evidence and statistics.
//
// Identity is structured. A candidate id includes its source snapshot and a
// digest of the rule, the exact sites and the proposition; a cross-revision
// correspondence is never implied by an equal display text. Judgments have
// exactly three states; there is no numerical confidence score.

///|
/// The source snapshot a record belongs to. The digest covers the module,
/// target and every selected file's content digest, so an edit changes it.
#derive(Eq, Debug)
pub struct SourceSnapshot {
  module_name : String
  target : String
  module_commit : @graph.Commit
  digest : String
}

///|
pub fn SourceSnapshot::new(
  module_name~ : String,
  target~ : String,
  module_commit~ : @graph.Commit,
  digest~ : String,
) -> SourceSnapshot {
  { module_name, target, module_commit, digest, }
}

///|
pub fn SourceSnapshot::id(self : SourceSnapshot) -> String {
  "snapshot-\{self.digest}"
}

///|
pub fn SourceSnapshot::module_name(self : SourceSnapshot) -> String {
  self.module_name
}

///|
pub fn SourceSnapshot::target(self : SourceSnapshot) -> String {
  self.target
}

///|
pub fn SourceSnapshot::digest(self : SourceSnapshot) -> String {
  self.digest
}

///|
pub fn SourceSnapshot::module_commit(self : SourceSnapshot) -> @graph.Commit {
  self.module_commit
}

///|
/// A requested entry. It wraps the scan's exact `EntryId`; the dataset never
/// rebuilds an entry identity from display text.
#derive(Eq, Hash, Debug)
pub struct EntryRef {
  entry : @scan.EntryId
}

///|
pub fn EntryRef::new(entry~ : @scan.EntryId) -> EntryRef {
  { entry, }
}

///|
pub fn EntryRef::entry_id(self : EntryRef) -> @scan.EntryId {
  self.entry
}

///|
/// Display only.
pub fn EntryRef::text(self : EntryRef) -> String {
  self.entry.text()
}

///|
pub fn EntryRef::package_path(self : EntryRef) -> String {
  self.entry.package_path()
}

///|
pub fn EntryRef::name(self : EntryRef) -> String {
  self.entry.name()
}

///|
pub fn EntryRef::depth(self : EntryRef) -> Int32 {
  self.entry.depth()
}

///|
/// The exact declaration identity of the entry.
pub fn EntryRef::declaration(self : EntryRef) -> @inventory.DeclarationId {
  self.entry.declaration()
}

///|
/// A source site, structurally: the defining package, the function name and
/// the edge path inside the function. This is identity, not display text.
#derive(Eq, Hash, Debug)
pub struct SiteRef {
  function_package : String
  function_name : String
  path : String
  /// Exact declaration when the site's owner is unambiguous.
  declaration : @inventory.DeclarationId?
  /// For a site of unknown owner, the occurrence it was observed at: the
  /// serialized entry id and the graph node. Such a site is never the same
  /// site as another observation of the same function and path.
  unresolved : (String, String)?
}

///|
pub fn SiteRef::new(
  function_package~ : String,
  function_name~ : String,
  path~ : String,
  declaration~ : @inventory.DeclarationId?,
  unresolved? : (String, String),
) -> SiteRef {
  { function_package, function_name, path, declaration, unresolved, }
}

///|
/// The occurrence a site of unknown owner was observed at, as (serialized
/// entry id, node); `None` when the owner is known or the dataset predates
/// the field.
pub fn SiteRef::unresolved(self : SiteRef) -> (String, String)? {
  self.unresolved
}

///|
pub fn SiteRef::declaration(self : SiteRef) -> @inventory.DeclarationId? {
  self.declaration
}

///|
pub fn SiteRef::text(self : SiteRef) -> String {
  let pkg = if self.function_package == "" {
    "<root>"
  } else {
    self.function_package
  }
  if self.path == "" {
    "\{pkg}::\{self.function_name}"
  } else {
    "\{pkg}::\{self.function_name}#\{self.path}"
  }
}

///|
/// One graph-local occurrence of a candidate. The node id is graph-local;
/// the entry and site make the occurrence meaningful across entries.
#derive(Eq, Debug)
pub struct OccurrenceRef {
  entry : EntryRef
  node : String
  site : SiteRef
  span : @source.Span
}

///|
pub fn OccurrenceRef::new(
  entry~ : EntryRef,
  node~ : String,
  site~ : SiteRef,
  span~ : @source.Span,
) -> OccurrenceRef {
  { entry, node, site, span, }
}

///|
pub fn OccurrenceRef::entry(self : OccurrenceRef) -> EntryRef {
  self.entry
}

///|
pub fn OccurrenceRef::node(self : OccurrenceRef) -> String {
  self.node
}

///|
pub fn OccurrenceRef::site(self : OccurrenceRef) -> SiteRef {
  self.site
}

///|
pub fn OccurrenceRef::span(self : OccurrenceRef) -> @source.Span {
  self.span
}

///|
/// A rule and its version: the configuration that produced a candidate.
#derive(Eq, Hash, Debug)
pub struct RuleConfig {
  id : String
  version : String
}

///|
pub fn RuleConfig::new(id~ : String, version~ : String) -> RuleConfig {
  { id, version, }
}

///|
pub fn RuleConfig::id(self : RuleConfig) -> String {
  self.id
}

///|
pub fn RuleConfig::version(self : RuleConfig) -> String {
  self.version
}

///|
/// The analysis configuration that produced a dataset, separate from the
/// source snapshot. Its identity covers everything that can change the
/// result: schema, analyzer build, target, rule order and versions, the
/// semantic model and its limits, and the exact selected declarations.
#derive(Eq, Debug)
pub struct AnalysisConfiguration {
  schema : String
  analyzer_version : String
  analyzer_commit : @graph.Commit
  target : String
  profile : String
  finding_scope : String
  depth : Int32
  rules : Array[RuleConfig]
  semantic_model_version : String
  semantic_max_variables : Int32
  semantic_evaluation_budget : Int32
  scope_packages : Array[String]
  scope_files : Array[String]
  scope_entries : Array[String]
  scope_declarations : Array[@inventory.DeclarationId]
}

///|
pub fn AnalysisConfiguration::new(
  schema~ : String,
  analyzer_version~ : String,
  analyzer_commit~ : @graph.Commit,
  target~ : String,
  profile~ : String,
  finding_scope~ : String,
  depth~ : Int32,
  rules~ : Array[RuleConfig],
  semantic_model_version~ : String,
  semantic_max_variables~ : Int32,
  semantic_evaluation_budget~ : Int32,
  scope_packages~ : Array[String],
  scope_files~ : Array[String],
  scope_entries~ : Array[String],
  scope_declarations~ : Array[@inventory.DeclarationId],
) -> AnalysisConfiguration {
  {
    schema,
    analyzer_version,
    analyzer_commit,
    target,
    profile,
    finding_scope,
    depth,
    rules: rules.copy(),
    semantic_model_version,
    semantic_max_variables,
    semantic_evaluation_budget,
    scope_packages: scope_packages.copy(),
    scope_files: scope_files.copy(),
    scope_entries: scope_entries.copy(),
    scope_declarations: scope_declarations.copy(),
  }
}

///|
pub fn AnalysisConfiguration::id(self : AnalysisConfiguration) -> String {
  "config-" + @inventory.digest_text(self.encode())
}

///|
pub fn AnalysisConfiguration::schema(self : AnalysisConfiguration) -> String {
  self.schema
}

///|
pub fn AnalysisConfiguration::analyzer_version(
  self : AnalysisConfiguration,
) -> String {
  self.analyzer_version
}

///|
pub fn AnalysisConfiguration::analyzer_commit(
  self : AnalysisConfiguration,
) -> @graph.Commit {
  self.analyzer_commit
}

///|
pub fn AnalysisConfiguration::target(self : AnalysisConfiguration) -> String {
  self.target
}

///|
pub fn AnalysisConfiguration::rules(
  self : AnalysisConfiguration,
) -> Array[RuleConfig] {
  self.rules.copy()
}

///|
pub fn AnalysisConfiguration::semantic_model_version(
  self : AnalysisConfiguration,
) -> String {
  self.semantic_model_version
}

///|
pub fn AnalysisConfiguration::semantic_limits(
  self : AnalysisConfiguration,
) -> (Int32, Int32) {
  (self.semantic_max_variables, self.semantic_evaluation_budget)
}

///|
pub fn AnalysisConfiguration::scope_declarations(
  self : AnalysisConfiguration,
) -> Array[@inventory.DeclarationId] {
  self.scope_declarations.copy()
}

///|
pub fn AnalysisConfiguration::profile(self : AnalysisConfiguration) -> String {
  self.profile
}

///|
pub fn AnalysisConfiguration::finding_scope(
  self : AnalysisConfiguration,
) -> String {
  self.finding_scope
}

///|
pub fn AnalysisConfiguration::depth(self : AnalysisConfiguration) -> Int32 {
  self.depth
}

///|
/// A candidate's identity: the source snapshot and a digest of the exact
/// rule/site/proposition. Two candidates with the same display text but
/// different sites or snapshots have different identities.
#derive(Eq, Hash, Debug)
pub struct CandidateId {
  snapshot : String
  digest : String
}

///|
pub fn CandidateId::new(snapshot~ : String, digest~ : String) -> CandidateId {
  { snapshot, digest, }
}

///|
pub fn CandidateId::text(self : CandidateId) -> String {
  "cand-\{self.digest}"
}

///|
pub fn CandidateId::snapshot(self : CandidateId) -> String {
  self.snapshot
}

///|
pub fn CandidateId::digest(self : CandidateId) -> String {
  self.digest
}

///|
/// The identity of an evidence record within a candidate.
#derive(Eq, Hash, Debug)
pub struct EvidenceId {
  candidate : String
  digest : String
}

///|
pub fn EvidenceId::new(candidate~ : String, digest~ : String) -> EvidenceId {
  { candidate, digest, }
}

///|
pub fn EvidenceId::text(self : EvidenceId) -> String {
  "ev-\{self.digest}"
}

///|
/// A judgment is proven, refuted, or unknown. It is never a probability and
/// never a number that looks like a confidence score.
#derive(Eq, Debug)
pub(all) enum Judgment {
  Proven(verification~ : String)
  Refuted(counterexample~ : Array[(String, Bool)], reason~ : String)
  Unknown(reason~ : String)
}

///|
pub fn Judgment::text(self : Judgment) -> String {
  match self {
    Proven(_) => "proven"
    Refuted(_) => "refuted"
    Unknown(_) => "unknown"
  }
}

///|
/// Why a judgment is unknown; empty for proven or refuted.
pub fn Judgment::reason(self : Judgment) -> String {
  match self {
    Unknown(reason~) => reason
    Refuted(reason~, ..) => reason
    Proven(_) => ""
  }
}

///|
/// The model a semantic claim was made under.
#derive(Eq, Debug)
pub struct ModelRef {
  id : String
  kind : String
  assumptions : Array[String]
  domain : Array[String]
}

///|
pub fn ModelRef::new(
  id~ : String,
  kind~ : String,
  assumptions~ : Array[String],
  domain~ : Array[String],
) -> ModelRef {
  { id, kind, assumptions: assumptions.copy(), domain: domain.copy(), }
}

///|
pub fn ModelRef::id(self : ModelRef) -> String {
  self.id
}

///|
pub fn ModelRef::kind(self : ModelRef) -> String {
  self.kind
}

///|
pub fn ModelRef::assumptions(self : ModelRef) -> Iter[String] {
  self.assumptions.iter()
}

///|
pub fn ModelRef::domain(self : ModelRef) -> Iter[String] {
  self.domain.iter()
}

///|
/// What an evidence record is about. A candidate-wide observation, a global
/// universal over every exact site, a single pair (the witness of a refuted
/// universal), or one exact condition site with its own path. The scope is part
/// of the record's identity: two records with the same proposition, verdict
/// and message about different sites are different records.
#derive(Eq, Debug)
pub(all) enum SubjectScope {
  /// Every distinct exact site of the candidate.
  AllSites
  /// Exactly two exact sites, both members of the candidate.
  SitePair
  /// Exactly one exact site of the candidate.
  ExactSite
}

///|
pub fn SubjectScope::text(self : SubjectScope) -> String {
  match self {
    AllSites => "all_sites"
    SitePair => "site_pair"
    ExactSite => "exact_site"
  }
}

///|
/// Strict decode; any other text is `None`, never a fuzzy match.
pub fn SubjectScope::parse(text : String) -> SubjectScope? {
  match text {
    "all_sites" => Some(AllSites)
    "site_pair" => Some(SitePair)
    "exact_site" => Some(ExactSite)
    _ => None
  }
}

///|
/// The path premise of one exact condition site, as the analyzer established
/// it at the site's evaluation point. `formula` is `None` when the path is
/// unavailable — never `True`. `provenance` lists the exact decisions the
/// premise was built from: `root`, `c<index>@<line>:<col>:<+|->` for a branch
/// decision, and `join(` / `)` brackets around joined alternatives.
#derive(Eq, Debug)
pub struct PathSubject {
  formula : String?
  provenance : Array[String]
}

///|
pub fn PathSubject::new(
  formula~ : String?,
  provenance~ : Array[String],
) -> PathSubject {
  { formula, provenance: provenance.copy(), }
}

///|
pub fn PathSubject::formula(self : PathSubject) -> String? {
  self.formula
}

///|
pub fn PathSubject::provenance(self : PathSubject) -> Array[String] {
  self.provenance.copy()
}

///|
/// The schema of the typed subject record attached to new evidence.
pub let evidence_subject_schema : String = "rille.evidence_subject/1"

///|
/// The exact subject of an evidence record. Sites are the candidate's own
/// structural site references with their exact declarations; the source
/// snapshot and target bind the subject to one analysis.
#derive(Eq, Debug)
pub struct EvidenceSubject {
  scope : SubjectScope
  sites : Array[SiteRef]
  source_snapshot : String
  target : String
  path : PathSubject?
}

///|
pub fn EvidenceSubject::new(
  scope~ : SubjectScope,
  sites~ : Array[SiteRef],
  source_snapshot~ : String,
  target~ : String,
  path~ : PathSubject? = None,
) -> EvidenceSubject {
  { scope, sites: sites.copy(), source_snapshot, target, path, }
}

///|
pub fn EvidenceSubject::scope(self : EvidenceSubject) -> SubjectScope {
  self.scope
}

///|
pub fn EvidenceSubject::sites(self : EvidenceSubject) -> Array[SiteRef] {
  self.sites.copy()
}

///|
pub fn EvidenceSubject::source_snapshot(self : EvidenceSubject) -> String {
  self.source_snapshot
}

///|
pub fn EvidenceSubject::target(self : EvidenceSubject) -> String {
  self.target
}

///|
pub fn EvidenceSubject::path(self : EvidenceSubject) -> PathSubject? {
  self.path
}

///|
/// The exact identity of one subject site, framed: every field of the site
/// and of its declaration is a length-prefixed atom, so no delimiter inside a
/// path or a name can make two different sites encode the same.
pub fn subject_site_key(site : SiteRef) -> String {
  let out = StringBuilder()
  for field in [site.function_package, site.function_name, site.path] {
    out.write_string(identity_atom(field))
  }
  match site.unresolved {
    Some((entry, node)) => {
      out.write_string(identity_atom("unresolved"))
      out.write_string(identity_atom(entry))
      out.write_string(identity_atom(node))
    }
    None => ()
  }
  match site.declaration {
    Some(d) => {
      out.write_string(identity_atom("declaration"))
      for
        field in [
          d.package_path(),
          d.file(),
          d.kind().name(),
          d.owner(),
          d.name(),
          d.start_line().to_string(),
          d.start_col().to_string(),
        ] {
        out.write_string(identity_atom(field))
      }
    }
    None => out.write_string(identity_atom("no_declaration"))
  }
  out.to_string()
}

///|
/// One evidence record: a proposition, its judgment, the model and
/// assumptions, and the verification method. `necessary` says whether the
/// proposition is a necessary obligation of a rewrite.
#derive(Eq, Debug)
pub struct EvidenceRecord {
  id : EvidenceId
  candidate : CandidateId
  /// The actual dataset that owns this evidence record.
  dataset : String
  proposition : String
  judgment : Judgment
  model : ModelRef?
  assumptions : Array[String]
  verification_method : String
  necessary : Bool
  details : String
  /// The exact typed subject. `None` only for records read from an older
  /// dataset or produced without one; such a record is an observation, never
  /// a scoped proof.
  subject : EvidenceSubject?
}

///|
pub fn EvidenceRecord::new(
  id~ : EvidenceId,
  candidate~ : CandidateId,
  dataset~ : String = "",
  proposition~ : String,
  judgment~ : Judgment,
  model~ : ModelRef?,
  assumptions~ : Array[String],
  verification_method~ : String,
  necessary~ : Bool,
  details~ : String,
  subject~ : EvidenceSubject? = None,
) -> EvidenceRecord {
  {
    id,
    candidate,
    dataset,
    proposition,
    judgment,
    model,
    assumptions: assumptions.copy(),
    verification_method,
    necessary,
    details,
    subject,
  }
}

///|
pub fn EvidenceRecord::subject(self : EvidenceRecord) -> EvidenceSubject? {
  self.subject
}

///|
pub fn EvidenceRecord::id(self : EvidenceRecord) -> EvidenceId {
  self.id
}

///|
pub fn EvidenceRecord::proposition(self : EvidenceRecord) -> String {
  self.proposition
}

///|
pub fn EvidenceRecord::judgment(self : EvidenceRecord) -> Judgment {
  self.judgment
}

///|
pub fn EvidenceRecord::verification_method(self : EvidenceRecord) -> String {
  self.verification_method
}

///|
pub fn EvidenceRecord::necessary(self : EvidenceRecord) -> Bool {
  self.necessary
}

///|
pub fn EvidenceRecord::details(self : EvidenceRecord) -> String {
  self.details
}

///|
pub fn EvidenceRecord::model(self : EvidenceRecord) -> ModelRef? {
  self.model
}

///|
pub fn EvidenceRecord::assumptions(self : EvidenceRecord) -> Iter[String] {
  self.assumptions.iter()
}

///|
/// The expected engineering benefit of acting on a candidate. It is kept
/// separate from correctness and is never a confidence score.
#derive(Eq, Debug)
pub(all) enum Benefit {
  OccurrenceCount(count~ : Int32)
  Unknown(reason~ : String)
}

///|
pub fn Benefit::text(self : Benefit) -> String {
  match self {
    OccurrenceCount(count~) => "\{count} occurrence(s)"
    Unknown(reason~) => "unknown: \{reason}"
  }
}

///|
/// A deduplicated candidate and every occurrence that produced it.
#derive(Debug)
pub struct Candidate {
  id : CandidateId
  rule : RuleConfig
  summary : String
  evidence : String
  sites : Array[SiteRef]
  occurrences : Array[OccurrenceRef]
  evidence_records : Array[EvidenceRecord]
  /// Aggregate of the necessary abstract obligations (not a proof of a
  /// transformation).
  mut correctness : Judgment
  /// The transformation the candidate proposes, when one is specified.
  mut transformation : String?
  /// Correctness of the actual transformation. It stays Unknown unless a
  /// transformation and a complete obligation set are present.
  mut transformation_correctness : Judgment
  mut benefit : Benefit
}

///|
pub fn Candidate::new(
  id~ : CandidateId,
  rule~ : RuleConfig,
  summary~ : String,
  evidence~ : String,
  sites~ : Array[SiteRef],
  occurrences~ : Array[OccurrenceRef],
) -> Candidate {
  {
    id,
    rule,
    summary,
    evidence,
    sites: sites.copy(),
    occurrences: occurrences.copy(),
    evidence_records: [],
    correctness: Unknown(reason="no necessary obligation set was checked"),
    transformation: None,
    transformation_correctness: Unknown(
      reason="no transformation was specified",
    ),
    benefit: OccurrenceCount(count=occurrences.length()),
  }
}

///|
pub fn Candidate::id(self : Candidate) -> CandidateId {
  self.id
}

///|
pub fn Candidate::rule(self : Candidate) -> RuleConfig {
  self.rule
}

///|
pub fn Candidate::summary(self : Candidate) -> String {
  self.summary
}

///|
pub fn Candidate::sites(self : Candidate) -> Iter[SiteRef] {
  self.sites.iter()
}

///|
pub fn Candidate::occurrences(self : Candidate) -> Iter[OccurrenceRef] {
  self.occurrences.iter()
}

///|
pub fn Candidate::evidence_records(self : Candidate) -> Iter[EvidenceRecord] {
  self.evidence_records.iter()
}

///|
pub fn Candidate::correctness(self : Candidate) -> Judgment {
  self.correctness
}

///|
pub fn Candidate::benefit(self : Candidate) -> Benefit {
  self.benefit
}

///|
/// One scanned entry, with its graph kept for bounded inspection.
pub struct EntryRecord {
  id : EntryRef
  file : String
  status : @inventory.CoverageStatus
  reasons : Array[String]
  graph : @graph.Graph?
  /// The artifact id of the stored graph, when this entry has one.
  graph_ref : String?
  /// The structural, resolution and semantic coverage of this entry, in that
  /// order. Empty for a record read from a dataset that did not store them.
  stages : Array[@inventory.CoverageRecord]
}

///|
pub fn EntryRecord::stages(
  self : EntryRecord,
) -> Array[@inventory.CoverageRecord] {
  self.stages.copy()
}

///|
pub fn EntryRecord::graph_ref(self : EntryRecord) -> String? {
  self.graph_ref
}

///|
pub fn EntryRecord::id(self : EntryRecord) -> EntryRef {
  self.id
}

///|
pub fn EntryRecord::file(self : EntryRecord) -> String {
  self.file
}

///|
pub fn EntryRecord::status(self : EntryRecord) -> @inventory.CoverageStatus {
  self.status
}

///|
pub fn EntryRecord::reasons(self : EntryRecord) -> Iter[String] {
  self.reasons.iter()
}

///|
pub fn EntryRecord::graph(self : EntryRecord) -> @graph.Graph? {
  self.graph
}

///|
/// A dataset diagnostic, including parser and inventory diagnostics.
#derive(Debug)
pub struct DiagnosticRecord {
  kind : String
  package_path : String
  file : String?
  message : String
}

///|
pub fn DiagnosticRecord::new(
  kind~ : String,
  package_path~ : String,
  file~ : String?,
  message~ : String,
) -> DiagnosticRecord {
  { kind, package_path, file, message, }
}

///|
/// The dataset statistics, derived from the records. No field is maintained
/// by a counting script.
#derive(Eq, Debug)
pub struct Statistics {
  entries_total : Int32
  entries_complete : Int32
  entries_partial : Int32
  entries_failed : Int32
  entries_not_run : Int32
  raw_candidates : Int32
  deduplicated_candidates : Int32
  candidates_proven : Int32
  candidates_refuted : Int32
  candidates_unknown : Int32
  evidence_proven : Int32
  evidence_refuted : Int32
  evidence_unknown : Int32
  evidence_necessary : Int32
  by_rule : Array[(String, Int32)]
  by_package : Array[(String, Int32)]
}

///|
pub fn Statistics::entries_total(self : Statistics) -> Int32 {
  self.entries_total
}

///|
pub fn Statistics::deduplicated_candidates(self : Statistics) -> Int32 {
  self.deduplicated_candidates
}

///|
/// The dataset.
pub struct Dataset {
  snapshot : SourceSnapshot
  configuration : AnalysisConfiguration
  /// The exact inputs the source snapshot was read from.
  snapshot_inputs : @inventory.SourceInputManifest
  /// The analysis key: source inputs plus configuration, independent of the
  /// stored bytes.
  analysis_key : String
  /// The dataset revision: analysis key plus every stored artifact digest.
  /// It is finalized when the dataset is serialized.
  mut dataset_id : String
  /// Whether every requested entry completed.
  completion_complete : Bool
  producer : @graph.Producer
  profile : String
  finding_scope : String
  inventory : @inventory.Inventory
  entries : Array[EntryRecord]
  candidates : Array[Candidate]
  /// Exact structural finding key for every candidate, captured at build
  /// time. It is never recomputed by heuristic matching.
  finding_keys : Map[CandidateId, @scan.FindingKey]
  /// Exact candidate id to its position in `candidates`, built once so a
  /// query never scans the list again.
  candidate_positions : Map[CandidateId, Int32]
  diagnostics : Array[DiagnosticRecord]
  raw_candidates : Int32
  mut statistics : Statistics
}

///|
pub fn Dataset::snapshot(self : Dataset) -> SourceSnapshot {
  self.snapshot
}

///|
pub fn Dataset::producer(self : Dataset) -> @graph.Producer {
  self.producer
}

///|
pub fn Dataset::inventory(self : Dataset) -> @inventory.Inventory {
  self.inventory
}

///|
pub fn Dataset::entries(self : Dataset) -> Iter[EntryRecord] {
  self.entries.iter()
}

///|
pub fn Dataset::candidates(self : Dataset) -> Iter[Candidate] {
  self.candidates.iter()
}

///|
pub fn Dataset::diagnostics(self : Dataset) -> Iter[DiagnosticRecord] {
  self.diagnostics.iter()
}

///|
pub fn Dataset::statistics(self : Dataset) -> Statistics {
  self.statistics
}

///|
pub fn Dataset::profile(self : Dataset) -> String {
  self.profile
}

///|
pub fn Dataset::finding_scope(self : Dataset) -> String {
  self.finding_scope
}

///|
pub fn Dataset::raw_candidates(self : Dataset) -> Int32 {
  self.raw_candidates
}

///|
/// Exact structural finding identity captured when the candidate was built.
pub fn Dataset::finding_key(
  self : Dataset,
  id : CandidateId,
) -> @scan.FindingKey? {
  self.finding_keys.get(id)
}

///|
pub fn Dataset::configuration(self : Dataset) -> AnalysisConfiguration {
  self.configuration
}

///|
pub fn Dataset::dataset_id(self : Dataset) -> String {
  self.dataset_id
}

///|
pub fn Dataset::analysis_key(self : Dataset) -> String {
  self.analysis_key
}

///|
pub fn EvidenceRecord::candidate(self : EvidenceRecord) -> CandidateId {
  self.candidate
}

///|
pub fn EvidenceRecord::dataset(self : EvidenceRecord) -> String {
  self.dataset
}
