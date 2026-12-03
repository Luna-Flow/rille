// Building the dataset from one scan. Every candidate, occurrence and
// evidence record is derived; the statistics are computed from the records
// at the end, never accumulated separately.

///|
fn append_field(buffer : StringBuilder, value : String) -> Unit {
  buffer.write_string(value.length().to_string())
  buffer.write_char(':')
  buffer.write_string(value)
  buffer.write_char('\n')
}

///|
fn relative_package(module_name : String, full_path : String) -> String {
  if full_path == module_name {
    ""
  } else if full_path.has_prefix(module_name + "/") {
    full_path.clamped_view(start=module_name.length() + 1).to_owned()
  } else {
    full_path
  }
}

///|
fn site_ref(
  module_name : String,
  site : @graph.SiteId,
  declaration : @inventory.DeclarationId?,
) -> SiteRef {
  SiteRef::new(
    function_package=relative_package(module_name, site.function.package_path),
    function_name=site.function.name,
    path=site.path,
    declaration~,
  )
}

///|
fn entry_ref(id : @scan.EntryId) -> EntryRef {
  EntryRef::new(entry=id)
}

///|
/// The artifact id of an entry's graph: source, configuration and the exact
/// entry, framed so no two components can be confused.
fn graph_artifact_id(
  source_id : String,
  config_id : String,
  entry : EntryRef,
) -> String {
  "g-" +
  @inventory.digest_text(
    identity_list("graph-artifact/v2", [
      identity_atom(source_id),
      identity_atom(config_id),
      entry_identity_encoding(entry),
    ]),
  )
}

///|
fn candidate_digest(
  rule : RuleConfig,
  sites : Array[SiteRef],
  summary : String,
) -> String {
  let buffer = StringBuilder()
  append_field(buffer, rule.id)
  append_field(buffer, rule.version)
  append_field(buffer, summary)
  for site in sites {
    append_field(buffer, site.function_package)
    append_field(buffer, site.function_name)
    append_field(buffer, site.path)
    match site.declaration {
      Some(declaration) => append_field(buffer, declaration.reference())
      None => append_field(buffer, "<unknown-declaration>")
    }
  }
  @inventory.digest_text(buffer.to_string())
}

///|
fn candidate_of_finding(
  snapshot : SourceSnapshot,
  finding : @scan.ScanFinding,
) -> Candidate {
  let sites : Array[SiteRef] = []
  // The anchor carries its exact owner, so no display-name lookup is needed
  // and an unknown owner stays unknown.
  for anchor in finding.sites() {
    let site_value = site_ref(
      snapshot.module_name,
      anchor.site(),
      anchor.declaration(),
    )
    if !sites.contains(site_value) {
      sites.push(site_value)
    }
  }
  let rule = RuleConfig::new(
    id=finding.rule_id(),
    version=finding.rule_version(),
  )
  let digest = candidate_digest(rule, sites, finding.summary())
  let id = CandidateId::new(snapshot=snapshot.id(), digest~)
  let occurrences : Array[OccurrenceRef] = []
  for occurrence in finding.occurrences() {
    occurrences.push(
      OccurrenceRef::new(
        entry=entry_ref(occurrence.entry()),
        node=occurrence.node().to_string(),
        site=site_ref(
          snapshot.module_name,
          occurrence.site(),
          occurrence.declaration(),
        ),
        span=occurrence.span(),
      ),
    )
  }
  Candidate::new(
    id~,
    rule~,
    summary=finding.summary(),
    evidence=finding.evidence(),
    sites~,
    occurrences~,
  )
}

///|
fn entry_record(
  entry : @scan.ScannedEntry,
  source_id : String,
  config_id : String,
) -> EntryRecord {
  let id = entry_ref(entry.id())
  let graph_ref = match entry.graph() {
    Some(_) => Some(graph_artifact_id(source_id, config_id, id))
    None => None
  }
  {
    id,
    file: entry.declaration().id().file(),
    status: entry.status(),
    reasons: entry.reasons().collect(),
    graph: entry.graph(),
    graph_ref,
  }
}

///|
fn diagnostic_records(scan : @scan.ScanResult) -> Array[DiagnosticRecord] {
  let out : Array[DiagnosticRecord] = []
  for diagnostic in scan.inventory().diagnostic_list() {
    out.push(
      DiagnosticRecord::new(
        kind=diagnostic.kind.text(),
        package_path=diagnostic.package_path,
        file=diagnostic.file,
        message=diagnostic.message,
      ),
    )
  }
  for entry in scan.entries() {
    for reason in entry.reasons() {
      out.push(
        DiagnosticRecord::new(
          kind="entry",
          package_path=entry.id().package_path(),
          file=Some(entry.declaration().id().file()),
          message=reason,
        ),
      )
    }
  }
  out
}

///|
fn statistics_of(
  entries : Array[EntryRecord],
  candidates : Array[Candidate],
  raw_candidates : Int32,
) -> Statistics {
  let mut entries_complete = 0
  let mut entries_partial = 0
  let mut entries_failed = 0
  let mut entries_not_run = 0
  for entry in entries {
    match entry.status {
      @inventory.CoverageStatus::Complete => entries_complete += 1
      @inventory.CoverageStatus::Partial => entries_partial += 1
      @inventory.CoverageStatus::Failed => entries_failed += 1
      @inventory.CoverageStatus::NotRun => entries_not_run += 1
    }
  }
  let mut candidates_proven = 0
  let mut candidates_refuted = 0
  let mut candidates_unknown = 0
  let mut evidence_proven = 0
  let mut evidence_refuted = 0
  let mut evidence_unknown = 0
  let mut evidence_necessary = 0
  let rule_counts : Map[String, Int32] = Map([])
  let package_counts : Map[String, Int32] = Map([])
  for candidate in candidates {
    match candidate.correctness {
      Proven(_) => candidates_proven += 1
      Refuted(_) => candidates_refuted += 1
      Unknown(_) => candidates_unknown += 1
    }
    let rule = candidate.rule.id
    rule_counts[rule] = rule_counts.get(rule).unwrap_or(0) + 1
    if candidate.sites.length() > 0 {
      let pkg = candidate.sites[0].function_package
      package_counts[pkg] = package_counts.get(pkg).unwrap_or(0) + 1
    }
    for evidence in candidate.evidence_records {
      if evidence.necessary {
        evidence_necessary += 1
      }
      match evidence.judgment {
        Proven(_) => evidence_proven += 1
        Refuted(_) => evidence_refuted += 1
        Unknown(_) => evidence_unknown += 1
      }
    }
  }
  let by_rule : Array[(String, Int32)] = []
  for key, count in rule_counts {
    by_rule.push((key, count))
  }
  by_rule.sort_by((a, b) => a.0.compare(b.0))
  let by_package : Array[(String, Int32)] = []
  for key, count in package_counts {
    by_package.push((key, count))
  }
  by_package.sort_by((a, b) => a.0.compare(b.0))
  {
    entries_total: entries.length(),
    entries_complete,
    entries_partial,
    entries_failed,
    entries_not_run,
    raw_candidates,
    deduplicated_candidates: candidates.length(),
    candidates_proven,
    candidates_refuted,
    candidates_unknown,
    evidence_proven,
    evidence_refuted,
    evidence_unknown,
    evidence_necessary,
    by_rule,
    by_package,
  }
}

///|
/// Builds the dataset from a scan. The source snapshot digest includes every
/// selected file's content, so two datasets with equal candidate ids always
/// describe the same source content.
pub fn Dataset::build(scan : @scan.ScanResult) -> Dataset {
  let snapshot = SourceSnapshot::new(
    module_name=scan.inventory().module_name(),
    target=scan.inventory().target(),
    module_commit=scan.producer().module_commit,
    digest=scan.inputs().digest(),
  )
  let configuration = AnalysisConfiguration::new(
    schema="rille.analysis/2",
    analyzer_version=scan.producer().version,
    analyzer_commit=scan.producer().commit,
    target=scan.inventory().target(),
    profile=scan.profile().text(),
    finding_scope=scan.finding_scope().text(),
    depth=scan.depth(),
    rules=scan
      .rule_configs()
      .map(pair => RuleConfig::new(id=pair.0, version=pair.1)),
    semantic_model_version=@semantic.model_version,
    semantic_max_variables=@semantic.model_max_variables,
    semantic_evaluation_budget=@semantic.model_evaluation_budget,
    scope_packages=scan.scope().packages().collect(),
    scope_files=scan.scope().files().collect(),
    scope_entries=scan
      .scope()
      .entries()
      .map(declaration => declaration.id().reference())
      .collect(),
    scope_declarations=scan
      .scope()
      .entries()
      .map(declaration => declaration.id())
      .collect(),
  )
  let dataset_id = "dataset-" +
    @inventory.digest_text(snapshot.id() + "|" + configuration.id())
  let source_id = snapshot.id()
  let config_id = configuration.id()
  let entries : Array[EntryRecord] = []
  for entry in scan.entries() {
    entries.push(entry_record(entry, source_id, config_id))
  }
  let candidates : Array[Candidate] = []
  let by_id : Map[CandidateId, Int32] = Map([])
  let finding_keys : Map[CandidateId, @scan.FindingKey] = Map([])
  for finding in scan.findings() {
    let candidate = candidate_of_finding(snapshot, finding)
    match by_id.get(candidate.id) {
      Some(i) => {
        // Same candidate identity from another entry: keep every occurrence
        // and the contextual evidence, never only the first.
        let target = candidates[i]
        for occurrence in candidate.occurrences {
          if !target.occurrences
            .iter()
            .any(o => o.entry == occurrence.entry && o.node == occurrence.node) {
            target.occurrences.push(occurrence)
          }
        }
      }
      None => {
        by_id[candidate.id] = candidates.length()
        finding_keys[candidate.id] = finding.key()
        candidates.push(candidate)
      }
    }
  }
  let diagnostics = diagnostic_records(scan)
  let statistics = statistics_of(entries, candidates, scan.raw_findings())
  {
    snapshot,
    configuration,
    dataset_id,
    producer: scan.producer(),
    profile: scan.profile().text(),
    finding_scope: scan.finding_scope().text(),
    inventory: scan.inventory(),
    entries,
    candidates,
    finding_keys,
    candidate_positions: by_id,
    diagnostics,
    raw_candidates: scan.raw_findings(),
    statistics,
  }
}
