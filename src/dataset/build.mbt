// Building the dataset from one scan. Every candidate, occurrence and
// evidence record is derived; the statistics are computed from the records
// at the end, never accumulated separately.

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
fn site_ref(module_name : String, anchor : @scan.SiteAnchor) -> SiteRef {
  let site = anchor.site()
  SiteRef::new(
    function_package=relative_package(module_name, site.function.package_path),
    function_name=site.function.name,
    path=site.path,
    declaration=anchor.declaration(),
    unresolved?=anchor
      .unresolved()
      .map(o => (EntryRef::new(entry=o.entry()).serialized_id(), o.node())),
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
/// The canonical candidate identity: the source snapshot, the rule, the
/// proposition summary and every site's structured identity (function, edge
/// path and the exact owning declaration, including its kind). `reference()`
/// never appears here: display text is not identity, and two distinct
/// FindingKeys therefore never share a digest.
fn candidate_digest(
  snapshot_id : String,
  rule : RuleConfig,
  sites : Array[SiteRef],
  summary : String,
) -> String {
  let site_encodings = sites.map(site => {
    let declaration_encoding = match site.declaration {
      Some(declaration) =>
        identity_list("site-declaration/v1", [
          identity_atom("some"),
          encode_declaration(declaration),
        ])
      None => identity_list("site-declaration/v1", [identity_atom("none")])
    }
    let fields = [
      identity_atom(site.function_package),
      identity_atom(site.function_name),
      identity_atom(site.path),
      declaration_encoding,
    ]
    // Only a site of unknown owner carries its occurrence, so the identity of
    // every owned site, and of every earlier candidate, is unchanged.
    match site.unresolved {
      Some((entry, node)) =>
        fields.push(
          identity_list("site-unresolved/v1", [
            identity_atom(entry),
            identity_atom(node),
          ]),
        )
      None => ()
    }
    identity_list("site/v1", fields)
  })
  @inventory.digest_text(
    identity_list("candidate/v2", [
      identity_atom(snapshot_id),
      identity_atom(rule.id),
      identity_atom(rule.version),
      identity_atom(summary),
      identity_list("sites", site_encodings),
    ]),
  )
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
    let site_value = site_ref(snapshot.module_name, anchor)
    if !sites.contains(site_value) {
      sites.push(site_value)
    }
  }
  let rule = RuleConfig::new(
    id=finding.rule_id(),
    version=finding.rule_version(),
  )
  let digest = candidate_digest(snapshot.id(), rule, sites, finding.summary())
  let id = CandidateId::new(snapshot=snapshot.id(), digest~)
  let occurrences : Array[OccurrenceRef] = []
  for occurrence in finding.occurrences() {
    occurrences.push(
      OccurrenceRef::new(
        entry=entry_ref(occurrence.entry()),
        node=occurrence.node().to_string(),
        site=site_ref(snapshot.module_name, occurrence.anchor()),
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
  stages : Array[@inventory.CoverageRecord],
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
    stages,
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
      @inventory.CoverageStatus::NotRequested => ()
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
  let source_id = snapshot.id()
  let config_id = configuration.id()
  let key = analysis_key(source_id, config_id)
  let entries : Array[EntryRecord] = []
  let stages_of : Map[String, Array[@inventory.CoverageRecord]] = Map([])
  for record in scan.coverage() {
    if record.scope_kind == "entry" {
      match stages_of.get(record.scope_id) {
        Some(list) => list.push(record)
        None => stages_of[record.scope_id] = [record]
      }
    }
  }
  for entry in scan.entries() {
    let stages = stages_of.get(entry.id().text()).unwrap_or([])
    entries.push(entry_record(entry, source_id, config_id, stages))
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
  let mut completion_complete = true
  for entry in entries {
    match entry.status {
      @inventory.CoverageStatus::Failed | @inventory.CoverageStatus::NotRun =>
        completion_complete = false
      _ => ()
    }
  }
  {
    snapshot,
    configuration,
    snapshot_inputs: scan.inputs(),
    analysis_key: key,
    dataset_id: key,
    completion_complete,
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
