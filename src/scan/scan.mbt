// One scoped scan: the same inventory and the same resolver answer every
// selector, so a repository, package, file or function scan differs only in
// what is reported and which entries are requested.
//
// Coverage is typed per entry. `Accounting::violations` must be empty: a
// successful graph construction is not a claim of complete semantic
// coverage, only of the coverage the profile actually established.

///|
/// What a scan computes.
#derive(Eq, Debug)
pub(all) enum Profile {
  /// The five existing structural rules only.
  Structural
  /// The structural rules plus on-demand local semantic evidence.
  Evidence
}

///|
pub fn Profile::text(self : Profile) -> String {
  match self {
    Structural => "structural"
    Evidence => "evidence"
  }
}

///|
/// Which findings a scan reports.
#derive(Eq, Debug)
pub(all) enum FindingScope {
  /// Only findings whose occurrences are in the selected source scope.
  Selected
  /// Findings from every entry the selected entries reach.
  Reachable
}

///|
pub fn FindingScope::text(self : FindingScope) -> String {
  match self {
    Selected => "selected"
    Reachable => "reachable"
  }
}

///|
/// The identity of one requested entry: the exact declaration that is drawn
/// and the call depth requested for it. Display text is derived and is never
/// an identity; two entries can share it and stay different entries.
#derive(Eq, Hash, Debug)
pub struct EntryId {
  declaration : @inventory.DeclarationId
  depth : Int32
}

///|
pub fn EntryId::new(
  declaration~ : @inventory.DeclarationId,
  depth~ : Int32,
) -> EntryId {
  { declaration, depth, }
}

///|
pub fn EntryId::declaration(self : EntryId) -> @inventory.DeclarationId {
  self.declaration
}

///|
pub fn EntryId::package_path(self : EntryId) -> String {
  self.declaration.package_path()
}

///|
pub fn EntryId::name(self : EntryId) -> String {
  self.declaration.display_name()
}

///|
pub fn EntryId::depth(self : EntryId) -> Int32 {
  self.depth
}

///|
/// Display only.
pub fn EntryId::text(self : EntryId) -> String {
  let pkg = if self.declaration.package_path() == "" {
    "<root>"
  } else {
    self.declaration.package_path()
  }
  "\{pkg}::\{self.declaration.display_name()}"
}

///|
/// One occurrence of a finding: the entry that reached it and the
/// graph-local node. The same site can occur in several entries.
#derive(Debug)
pub struct ScanOccurrence {
  entry : EntryId
  node : @graph.NodeId
  site : @graph.SiteId
  span : @source.Span
  /// Exact declaration owning the site, when it is unambiguous.
  declaration : @inventory.DeclarationId?
}

///|
pub fn ScanOccurrence::entry(self : ScanOccurrence) -> EntryId {
  self.entry
}

///|
pub fn ScanOccurrence::node(self : ScanOccurrence) -> @graph.NodeId {
  self.node
}

///|
pub fn ScanOccurrence::site(self : ScanOccurrence) -> @graph.SiteId {
  self.site
}

///|
pub fn ScanOccurrence::span(self : ScanOccurrence) -> @source.Span {
  self.span
}

///|
pub fn ScanOccurrence::declaration(
  self : ScanOccurrence,
) -> @inventory.DeclarationId? {
  self.declaration
}

///|
/// The identity of one occurrence inside a scan: the entry that reached it and
/// the graph-local node. A node id means nothing without its entry, so the two
/// are one identity and the display text is not involved.
#derive(Eq, Hash, Debug)
pub struct OccurrenceId {
  entry : EntryId
  node : String
}

///|
pub fn OccurrenceId::new(entry~ : EntryId, node~ : String) -> OccurrenceId {
  { entry, node, }
}

///|
pub fn OccurrenceId::entry(self : OccurrenceId) -> EntryId {
  self.entry
}

///|
pub fn OccurrenceId::node(self : OccurrenceId) -> String {
  self.node
}

///|
pub fn ScanOccurrence::identity(self : ScanOccurrence) -> OccurrenceId {
  OccurrenceId::new(entry=self.entry, node=self.node.to_string())
}

///|
/// A structural site together with the exact declaration that owns it. An
/// unknown owner stays unknown: it is never replaced by a display-name match
/// against another declaration. A site of unknown owner also keeps the one
/// occurrence it was observed at (`unresolved`), so two such observations are
/// never one site because their bare site ids are equal: nothing says they
/// are the same declaration's site.
#derive(Eq, Hash, Debug)
pub struct SiteAnchor {
  site : @graph.SiteId
  declaration : @inventory.DeclarationId?
  unresolved : OccurrenceId?
}

///|
pub fn SiteAnchor::new(
  site~ : @graph.SiteId,
  declaration~ : @inventory.DeclarationId?,
  unresolved? : OccurrenceId,
) -> SiteAnchor {
  { site, declaration, unresolved, }
}

///|
/// The occurrence a site of unknown owner was observed at; `None` when the
/// owner is known.
pub fn SiteAnchor::unresolved(self : SiteAnchor) -> OccurrenceId? {
  self.unresolved
}

///|
pub fn SiteAnchor::site(self : SiteAnchor) -> @graph.SiteId {
  self.site
}

///|
pub fn SiteAnchor::declaration(self : SiteAnchor) -> @inventory.DeclarationId? {
  self.declaration
}

///|
/// The identity used to deduplicate cross-entry structural findings. The
/// sites are structured and carry their exact declaration ownership, and the
/// summary is part of the identity so two rules that report the same site for
/// different propositions stay apart.
#derive(Eq, Hash, Debug)
pub struct FindingKey {
  rule_id : String
  rule_version : String
  sites : Array[SiteAnchor]
  summary : String
}

///|
pub fn FindingKey::new(
  rule_id~ : String,
  rule_version~ : String,
  sites~ : Array[SiteAnchor],
  summary~ : String,
) -> FindingKey {
  { rule_id, rule_version, sites: sites.copy(), summary, }
}

///|
pub fn FindingKey::rule_id(self : FindingKey) -> String {
  self.rule_id
}

///|
pub fn FindingKey::rule_version(self : FindingKey) -> String {
  self.rule_version
}

///|
pub fn FindingKey::sites(self : FindingKey) -> Array[SiteAnchor] {
  self.sites.copy()
}

///|
pub fn FindingKey::summary(self : FindingKey) -> String {
  self.summary
}

///|
/// A structural finding with every occurrence that produced it.
#derive(Debug)
pub struct ScanFinding {
  rule_id : String
  rule_version : String
  summary : String
  evidence : String
  sites : Array[SiteAnchor]
  occurrences : Array[ScanOccurrence]
}

///|
pub fn ScanFinding::rule_id(self : ScanFinding) -> String {
  self.rule_id
}

///|
pub fn ScanFinding::rule_version(self : ScanFinding) -> String {
  self.rule_version
}

///|
pub fn ScanFinding::summary(self : ScanFinding) -> String {
  self.summary
}

///|
pub fn ScanFinding::evidence(self : ScanFinding) -> String {
  self.evidence
}

///|
pub fn ScanFinding::sites(self : ScanFinding) -> Iter[SiteAnchor] {
  self.sites.iter()
}

///|
pub fn ScanFinding::occurrences(self : ScanFinding) -> Iter[ScanOccurrence] {
  self.occurrences.iter()
}

///|
/// The exact structural identity of this finding: rule id, rule version,
/// exact sites and summary. Occurrence count is not part of it, so two
/// findings with equal counts but different sites are different.
pub fn ScanFinding::key(self : ScanFinding) -> FindingKey {
  FindingKey::new(
    rule_id=self.rule_id,
    rule_version=self.rule_version,
    sites=self.sites.copy(),
    summary=self.summary,
  )
}

///|
/// A scanned entry.
pub struct ScannedEntry {
  id : EntryId
  declaration : @inventory.Declaration
  status : @inventory.CoverageStatus
  reasons : Array[String]
  graph : @graph.Graph?
  findings : Array[ScanFinding]
}

///|
pub fn ScannedEntry::id(self : ScannedEntry) -> EntryId {
  self.id
}

///|
pub fn ScannedEntry::declaration(self : ScannedEntry) -> @inventory.Declaration {
  self.declaration
}

///|
pub fn ScannedEntry::status(self : ScannedEntry) -> @inventory.CoverageStatus {
  self.status
}

///|
pub fn ScannedEntry::reasons(self : ScannedEntry) -> Iter[String] {
  self.reasons.iter()
}

///|
pub fn ScannedEntry::graph(self : ScannedEntry) -> @graph.Graph? {
  self.graph
}

///|
pub fn ScannedEntry::findings(self : ScannedEntry) -> Iter[ScanFinding] {
  self.findings.iter()
}

///|
/// A complete scan result.
pub struct ScanResult {
  inventory : @inventory.Inventory
  /// The exact inputs this scan read, captured by the repository.
  inputs : @inventory.SourceInputManifest
  producer : @graph.Producer
  scope : @inventory.SelectedScope
  profile : Profile
  finding_scope : FindingScope
  depth : Int32
  entries : Array[ScannedEntry]
  findings : Array[ScanFinding]
  /// The exact rule ids and versions used by this scan.
  rule_configs : Array[(String, String)]
  /// Findings before cross-entry deduplication. The difference from
  /// `findings.length()` is the deduplication yield, not a quality claim.
  raw_findings : Int32
  coverage : Array[@inventory.CoverageRecord]
}

///|
pub fn ScanResult::inventory(self : ScanResult) -> @inventory.Inventory {
  self.inventory
}

///|
/// The inputs this scan read, with their canonical identity.
pub fn ScanResult::inputs(self : ScanResult) -> @inventory.SourceInputManifest {
  self.inputs
}

///|
pub fn ScanResult::producer(self : ScanResult) -> @graph.Producer {
  self.producer
}

///|
pub fn ScanResult::scope(self : ScanResult) -> @inventory.SelectedScope {
  self.scope
}

///|
pub fn ScanResult::profile(self : ScanResult) -> Profile {
  self.profile
}

///|
pub fn ScanResult::finding_scope(self : ScanResult) -> FindingScope {
  self.finding_scope
}

///|
pub fn ScanResult::depth(self : ScanResult) -> Int32 {
  self.depth
}

///|
pub fn ScanResult::entries(self : ScanResult) -> Iter[ScannedEntry] {
  self.entries.iter()
}

///|
pub fn ScanResult::raw_findings(self : ScanResult) -> Int32 {
  self.raw_findings
}

///|
pub fn ScanResult::rule_configs(self : ScanResult) -> Array[(String, String)] {
  self.rule_configs.copy()
}

///|
pub fn ScanResult::findings(self : ScanResult) -> Iter[ScanFinding] {
  self.findings.iter()
}

///|
pub fn ScanResult::coverage(
  self : ScanResult,
) -> Iter[@inventory.CoverageRecord] {
  self.coverage.iter()
}

///|
/// The accounting of the scan: file counters from the inventory and entry
/// counters from the scan's own coverage records.
pub fn ScanResult::accounting(self : ScanResult) -> @inventory.Accounting {
  @inventory.Accounting::new(
    self.inventory.file_list(),
    self.coverage.filter(record => record.dimension == "structural"),
  )
}

///|
fn structural_rules() -> @audit.RuleSet raise {
  let rules = @audit.RuleSet::singleton(
      @structural.repeated_condition_text(min_length=8),
    )
    .combine(@audit.RuleSet::singleton(@structural.deep_nesting(min_depth=2)))
    .combine(
      @audit.RuleSet::singleton(@structural.decision_density(min_decisions=10)),
    )
    .combine(@audit.RuleSet::singleton(@structural.similar_branch_shape()))
    .combine(@audit.RuleSet::singleton(@structural.similar_loop_shape()))
  rules
}

///|
fn entry_identity(
  declaration : @inventory.Declaration,
  depth : Int32,
) -> EntryId {
  EntryId::new(declaration=declaration.id(), depth~)
}

///|
/// Whether a finding is inside the selected source scope. Selected mode
/// restricts reporting, never resolution: a finding is kept only when every
/// occurrence's file is a selected file.
fn finding_in_scope(
  finding : ScanFinding,
  scope : @inventory.SelectedScope,
) -> Bool {
  for occurrence in finding.occurrences {
    match occurrence.declaration {
      Some(declaration) =>
        if !scope.contains_declaration(declaration) {
          return false
        }
      None => return false
    }
  }
  true
}

///|
/// Resolves the occurrences of one finding in the graph of entry `id`: each
/// node with the declaration that owns it, the declaration of the function
/// expansion that contains it, found by where that expansion starts. The
/// second value lists the occurrences that are not nodes of the graph.
fn resolve_occurrences(
  graph : @graph.Graph,
  enclosing : Map[@graph.NodeId, @graph.Node],
  declarations : Map[DeclarationStart, Array[@inventory.DeclarationId]],
  repository : @inventory.Repository,
  id : EntryId,
  occurrences : Iter[@graph.NodeId],
) -> (Array[ScanOccurrence], Array[@graph.NodeId]) {
  let resolved : Array[ScanOccurrence] = []
  let missing : Array[@graph.NodeId] = []
  for occurrence_id in occurrences {
    match graph.node(occurrence_id) {
      Some(node) => {
        let declaration = match enclosing.get(node.id) {
          Some(function) =>
            owning_declaration(declarations, repository, function)
          None => None
        }
        resolved.push({
          entry: id,
          node: node.id,
          site: node.site,
          span: node.span,
          declaration,
        })
      }
      None => missing.push(occurrence_id)
    }
  }
  (resolved, missing)
}

///|
/// The site anchor of an occurrence: its site and owning declaration, or,
/// when the owner is not known, its site and the occurrence itself.
pub fn ScanOccurrence::anchor(self : ScanOccurrence) -> SiteAnchor {
  match self.declaration {
    Some(_) => SiteAnchor::new(site=self.site, declaration=self.declaration)
    None =>
      SiteAnchor::new(
        site=self.site,
        declaration=None,
        unresolved=self.identity(),
      )
  }
}

///|
/// The exact site anchors of one finding, from its resolved occurrences: one
/// anchor per distinct (site, owning declaration), in order of first
/// appearance. An occurrence of unknown owner is an anchor of its own, never
/// merged with another occurrence of the same site id. The second value
/// lists, once each, the sites some occurrence of which has no known owner,
/// so the caller can report the finding's ownership as incomplete.
fn exact_site_anchors(
  resolved : Array[ScanOccurrence],
) -> (Array[SiteAnchor], Array[@graph.SiteId]) {
  let anchors : Array[SiteAnchor] = []
  let unowned : Array[@graph.SiteId] = []
  for occurrence in resolved {
    let anchor = occurrence.anchor()
    if !anchors.contains(anchor) {
      anchors.push(anchor)
    }
    if occurrence.declaration() is None && !unowned.contains(occurrence.site()) {
      unowned.push(occurrence.site())
    }
  }
  (anchors, unowned)
}

///|
/// Whether a finding's sites and occurrences describe each other exactly:
/// the anchor of every occurrence is one of the sites, and every site is the
/// anchor of at least one occurrence. Compared as structured values, never
/// by display text.
pub fn ScanFinding::sites_match_occurrences(self : ScanFinding) -> Bool {
  let anchor_of = (o : ScanOccurrence) => o.anchor()
  self.occurrences.iter().all(o => self.sites.contains(anchor_of(o))) &&
  self.sites
  .iter()
  .all(s => self.occurrences.iter().any(o => anchor_of(o) == s))
}

///|
/// Adds a finding to the deduplicating index. Equal structural findings keep
/// every occurrence; a contextual difference in the summary stays a
/// different finding.
fn merge_finding(
  findings : Array[ScanFinding],
  index : Map[FindingKey, Int32],
  rule_id : String,
  rule_version : String,
  summary : String,
  evidence : String,
  sites : Array[SiteAnchor],
  occurrence : ScanOccurrence,
) -> Unit {
  let key : FindingKey = {
    rule_id,
    rule_version,
    sites: sites.copy(),
    summary,
  }
  match index.get(key) {
    Some(i) => {
      let target = findings[i]
      let identity = occurrence.identity()
      if !target.occurrences.iter().any(o => o.identity() == identity) {
        target.occurrences.push(occurrence)
      }
    }
    None => {
      index[key] = findings.length()
      findings.push({
        rule_id,
        rule_version,
        summary,
        evidence,
        sites: sites.copy(),
        occurrences: [occurrence],
      })
    }
  }
}

///|
fn compare_occurrence(a : ScanOccurrence, b : ScanOccurrence) -> Int32 {
  let c = @inventory.compare_declaration_id(
    a.entry.declaration(),
    b.entry.declaration(),
  )
  if c != 0 {
    return c
  }
  let c = a.entry.depth().compare(b.entry.depth())
  if c != 0 {
    return c
  }
  a.node.to_string().compare(b.node.to_string())
}

///|
fn sort_findings(findings : Array[ScanFinding]) -> Unit {
  for finding in findings {
    finding.occurrences.sort_by(compare_occurrence)
  }
  findings.sort_by((a, b) => {
    let c = a.rule_id.compare(b.rule_id)
    if c != 0 {
      return c
    }
    let c = a.summary.compare(b.summary)
    if c != 0 {
      return c
    }
    a.sites
    .map(s => s.site.to_string())
    .join("|")
    .compare(b.sites.map(s => s.site.to_string()).join("|"))
  })
}

///|
fn file_has_parser_diagnostics(
  inventory : @inventory.Inventory,
  file : String,
) -> Bool {
  inventory
  .diagnostic_list()
  .iter()
  .any(d => d.kind is Parser && d.file is Some(path) && path == file)
}

///|
/// Whether the inventory reports the target condition of `file` as not
/// understood.
fn file_has_unknown_target(
  inventory : @inventory.Inventory,
  file : String,
) -> Bool {
  inventory
  .diagnostic_list()
  .iter()
  .any(d => d.kind is UnknownTarget && d.file is Some(path) && path == file)
}

///|
/// Where a declaration starts: its package, file and the start of its span.
/// No two declarations of one file start at the same position, so this names
/// one declaration; the display name is checked against it, never used to
/// find it.
#derive(Eq, Hash)
priv struct DeclarationStart {
  package_path : String
  file : String
  start_line : Int32
  start_col : Int32
}

///|
fn declaration_starts(
  inventory : @inventory.Inventory,
) -> Map[DeclarationStart, Array[@inventory.DeclarationId]] {
  let map : Map[DeclarationStart, Array[@inventory.DeclarationId]] = Map([])
  for declaration in inventory.declaration_list() {
    let id = declaration.id()
    let key : DeclarationStart = {
      package_path: id.package_path(),
      file: id.file(),
      start_line: id.start_line(),
      start_col: id.start_col(),
    }
    match map.get(key) {
      Some(ids) => ids.push(id)
      None => map[key] = [id]
    }
  }
  map
}

///|
/// For every node of `graph`, the function expansion that contains it: the
/// nearest `Function` node on the path from the root, the node itself when it
/// is one. A callee expanded at a call owns the nodes of its own body.
fn enclosing_functions(graph : @graph.Graph) -> Map[@graph.NodeId, @graph.Node] {
  let owners : Map[@graph.NodeId, @graph.Node] = Map([])
  let root = graph.root()
  let stack : Array[(@graph.Node, @graph.Node)] = [(root, root)]
  while stack.pop() is Some((node, owner)) {
    let own = if node.is_function() { node } else { owner }
    owners[node.id] = own
    for child in graph.children(node) {
      stack.push((child.1, own))
    }
  }
  owners
}

///|
/// The exact declaration whose body is the function expansion `function`:
/// the one declaration that starts where the expansion's span starts and
/// carries its display name. Anything else (no such declaration, or more
/// than one) is unknown ownership, never a guess.
fn owning_declaration(
  starts : Map[DeclarationStart, Array[@inventory.DeclarationId]],
  repository : @inventory.Repository,
  function : @graph.Node,
) -> @inventory.DeclarationId? {
  let key = match function.kind() {
    Function(key) => key
    _ => return None
  }
  let package_path = match repository.relative_package_path(key.package_path) {
    Some(path) => path
    None => key.package_path
  }
  let start : DeclarationStart = {
    package_path,
    file: function.span.file,
    start_line: function.span.start_line,
    start_col: function.span.start_col,
  }
  match starts.get(start) {
    Some([id]) if id.display_name() == key.name => Some(id)
    _ => None
  }
}

///|
fn graph_belongs_to(
  graph : @graph.Graph,
  declaration : @inventory.Declaration,
  full_package : String,
) -> Bool {
  let root = graph.root()
  root.span == declaration.span() &&
  root.site.function.package_path == full_package &&
  root.site.function.name == declaration.id().display_name()
}

///|
/// The semantic coverage of one entry: it is not requested for a structural
/// profile, and otherwise reflects the source-level diagnostics (parser
/// problems) that keep the local semantic model from being complete. Model
/// budget exhaustion and unsupported syntax are recorded on evidence records.
fn semantic_coverage(
  profile : Profile,
  reason : String?,
) -> (@inventory.CoverageStatus, Array[String]) {
  match profile {
    Structural =>
      (
        @inventory.CoverageStatus::NotRequested,
        ["not requested for a structural profile"],
      )
    Evidence =>
      match reason {
        Some(text) => (@inventory.CoverageStatus::Partial, [text])
        None => (@inventory.CoverageStatus::Complete, [])
      }
  }
}

///|
/// Pushes the three coverage records of one entry. The structural dimension
/// drives the accounting; resolution and semantic are reported without ever
/// claiming that a drawn graph is semantically complete.
fn push_entry_coverage(
  coverage : Array[@inventory.CoverageRecord],
  id : EntryId,
  structural~ : @inventory.CoverageStatus,
  structural_reasons~ : Array[String],
  resolution~ : @inventory.CoverageStatus,
  resolution_reasons~ : Array[String],
  semantic~ : @inventory.CoverageStatus,
  semantic_reasons~ : Array[String],
) -> Unit {
  coverage.push(
    @inventory.CoverageRecord::new(
      scope_kind="entry",
      scope_id=id.text(),
      dimension="structural",
      status=structural,
      reasons=structural_reasons,
    ),
  )
  coverage.push(
    @inventory.CoverageRecord::new(
      scope_kind="entry",
      scope_id=id.text(),
      dimension="resolution",
      status=resolution,
      reasons=resolution_reasons,
    ),
  )
  coverage.push(
    @inventory.CoverageRecord::new(
      scope_kind="entry",
      scope_id=id.text(),
      dimension="semantic",
      status=semantic,
      reasons=semantic_reasons,
    ),
  )
}

///|
/// The unresolved calls and unknown targets of a drawn graph. Resolution
/// coverage is complete only when every call resolved and every target is
/// known.
fn graph_resolution_reasons(graph : @graph.Graph) -> Array[String] {
  let reasons : Array[String] = []
  for node in graph.nodes() {
    match node.kind() {
      @graph.NodeKind::Call(callee~, resolution~, target~) => {
        match resolution {
          @graph.Resolution::Unresolved(reason) =>
            reasons.push("unresolved call \{callee}: \{reason.message()}")
          _ => ()
        }
        match target {
          @graph.TargetChoice::Unknown(file~) =>
            reasons.push("unknown target for \{callee}: \{file}")
          _ => ()
        }
      }
      _ => ()
    }
  }
  reasons
}

///|
/// Runs a scoped scan. The resolver is created once and reused for every
/// entry; resolution always sees the whole module.
pub fn scan(
  repository : @inventory.Repository,
  selection : @inventory.Selection,
  profile~ : Profile,
  findings~ : FindingScope,
  depth~ : Int32,
  producer~ : @graph.Producer,
) -> ScanResult raise {
  let inventory = @inventory.Inventory::build(repository)
  let declarations = declaration_starts(inventory)
  let scope = inventory.select(selection)
  let workspace = repository.workspace()
  let resolver = @resolve.Resolver::new(workspace)
  let rules = structural_rules()
  let entries : Array[ScannedEntry] = []
  let all_findings : Array[ScanFinding] = []
  let finding_index : Map[FindingKey, Int32] = Map([])
  let mut raw_findings = 0
  let coverage : Array[@inventory.CoverageRecord] = []
  for declaration in scope.entries() {
    let id = entry_identity(declaration, depth)
    let full_package = repository.full_package_path(
      declaration.id().package_path(),
    )
    // The root is the selected declaration itself, retrieved by its exact
    // identity: its display name is never looked up again, so another
    // declaration of the same name cannot be drawn in its place.
    let outcome = try
      @walk.draw_exact(
        resolver,
        declaration.id().exact_definition(full_package~),
        depth~,
      )
    catch {
      e => Err("\{e}")
    } noraise {
      graph => Ok(graph)
    }
    match outcome {
      Err(reason) => {
        entries.push({
          id,
          declaration,
          status: @inventory.CoverageStatus::Failed,
          reasons: [reason],
          graph: None,
          findings: [],
        })
        let (semantic_status, semantic_reasons) = semantic_coverage(
          profile,
          Some("the graph could not be drawn"),
        )
        push_entry_coverage(
          coverage,
          id,
          structural=@inventory.CoverageStatus::Failed,
          structural_reasons=[reason],
          resolution=@inventory.CoverageStatus::NotRun,
          resolution_reasons=["the graph could not be drawn"],
          semantic=semantic_status,
          semantic_reasons~,
        )
      }
      Ok(graph) => {
        if !graph_belongs_to(graph, declaration, full_package) {
          let reason = "the drawn graph does not belong to the requested declaration " +
            declaration.id().reference()
          entries.push({
            id,
            declaration,
            status: @inventory.CoverageStatus::Failed,
            reasons: [reason],
            graph: None,
            findings: [],
          })
          let (semantic_status, semantic_reasons) = semantic_coverage(
            profile,
            Some("the drawn graph does not belong to the requested declaration"),
          )
          push_entry_coverage(
            coverage,
            id,
            structural=@inventory.CoverageStatus::Failed,
            structural_reasons=[reason],
            resolution=@inventory.CoverageStatus::NotRun,
            resolution_reasons=[
              "the drawn graph does not belong to the requested declaration",
            ],
            semantic=semantic_status,
            semantic_reasons~,
          )
          continue
        }
        let enclosing = enclosing_functions(graph)
        let subject = @audit.Subject::new(graph, producer)
        let report = rules.run(subject)
        let mut partial = false
        let reasons : Array[String] = []
        for execution in report.reports() {
          let rule_report = execution.report()
          match rule_report.status() {
            @audit.RuleStatus::Partial => partial = true
            @audit.RuleStatus::Skipped => partial = true
            _ => ()
          }
          for diagnostic in rule_report.diagnostics() {
            reasons.push("\{execution.id()}: \{diagnostic}")
          }
          for finding in rule_report.findings() {
            raw_findings += 1
            // Resolve every occurrence once, keeping the declaration that owns
            // it. The anchors are built from these resolved occurrences, never
            // from the finding's bare site ids: two declarations can share a
            // site id, and a site id cannot say which one it came from.
            let (resolved, missing) = resolve_occurrences(
              graph,
              enclosing,
              declarations,
              repository,
              id,
              finding.occurrences(),
            )
            for occurrence_id in missing {
              partial = true
              reasons.push(
                "\{execution.id()}: finding anchor \{occurrence_id} is not a node of the graph",
              )
            }
            let (anchors, unowned) = exact_site_anchors(resolved)
            for site in unowned {
              // No declaration is guessed: the observation is kept with its
              // owner unknown, and the entry says so.
              partial = true
              reasons.push(
                "\{execution.id()}: the declaration owning site \{site} is not known",
              )
            }
            for occurrence in resolved {
              merge_finding(
                all_findings,
                finding_index,
                execution.id(),
                execution.version(),
                finding.summary(),
                finding.evidence(),
                anchors,
                occurrence,
              )
            }
          }
        }
        let parser_partial = file_has_parser_diagnostics(
          inventory,
          declaration.id().file(),
        )
        let gate_unknown = match declaration.target() {
          Unknown(raw) => {
            reasons.push(
              "the declaration's \{raw} is not understood, so whether it is built for this target is unknown",
            )
            true
          }
          _ => false
        }
        // An item-level condition that holds does not settle whether the
        // declaration is built for the target when its file's condition is
        // not understood.
        let file_unknown = file_has_unknown_target(
          inventory,
          declaration.id().file(),
        )
        if file_unknown {
          reasons.push(
            "the target condition of the declaration's file is not understood, so whether it is built for this target is unknown",
          )
        }
        let status = if partial ||
          parser_partial ||
          gate_unknown ||
          file_unknown {
          if parser_partial {
            reasons.push("the declaration's file has parser diagnostics")
          }
          @inventory.CoverageStatus::Partial
        } else {
          @inventory.CoverageStatus::Complete
        }

        entries.push({
          id,
          declaration,
          status,
          reasons,
          graph: Some(graph),
          findings: [],
        })
        let resolution_reasons = graph_resolution_reasons(graph)
        let resolution_status = if resolution_reasons.length() > 0 {
          @inventory.CoverageStatus::Partial
        } else {
          @inventory.CoverageStatus::Complete
        }
        let (semantic_status, semantic_reasons) = semantic_coverage(
          profile,
          if parser_partial {
            Some("the declaration's file has parser diagnostics")
          } else {
            None
          },
        )
        push_entry_coverage(
          coverage,
          id,
          structural=status,
          structural_reasons=reasons,
          resolution=resolution_status,
          resolution_reasons~,
          semantic=semantic_status,
          semantic_reasons~,
        )
      }
    }
  }
  // The per-entry findings were already merged globally during scanning;
  // collect the global index's values in deterministic order.
  let global : Array[ScanFinding] = []
  for finding in all_findings {
    match findings {
      Reachable => global.push(finding)
      Selected => if finding_in_scope(finding, scope) { global.push(finding) }
    }
  }
  sort_findings(global)
  // Index findings by entry once; a per-entry scan of the global finding list
  // would be quadratic in the number of entries and findings.
  let findings_by_entry : Map[EntryId, Array[ScanFinding]] = Map([])
  for finding in global {
    let seen : Map[EntryId, Unit] = Map([])
    for occurrence in finding.occurrences {
      if !seen.contains(occurrence.entry) {
        seen[occurrence.entry] = ()
        match findings_by_entry.get(occurrence.entry) {
          Some(list) => list.push(finding)
          None => findings_by_entry[occurrence.entry] = [finding]
        }
      }
    }
  }
  let entries_with_findings : Array[ScannedEntry] = []
  for entry in entries {
    entries_with_findings.push({
      ..entry,
      findings: findings_by_entry.get(entry.id).unwrap_or([]),
    })
  }
  {
    inventory,
    inputs: repository.inputs(),
    producer,
    scope,
    profile,
    finding_scope: findings,
    depth,
    entries: entries_with_findings,
    findings: global,
    rule_configs: structural_rule_configs(),
    raw_findings,
    coverage,
  }
}

///|
/// The structural scan's rule set is also exposed, so a caller can use the
/// exact same rules without duplicating thresholds.
pub fn structural_rule_set() -> @audit.RuleSet raise {
  structural_rules()
}

///|
fn structural_rule_configs() -> Array[(String, String)] {
  [
    ("structural/repeated_condition_text", "1;min_length=8"),
    ("structural/deep_nesting", "1;min_depth=2"),
    ("structural/decision_density", "1;min_decisions=10"),
    ("structural/similar_branch_shape", "2"),
    ("structural/similar_loop_shape", "2"),
  ]
}
