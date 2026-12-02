// `rille audit`: a batch of entries audited by the structural rules, in one
// deterministic `rille.audit/1` document. One resolver is reused for every
// entry, so each package is read once; a failing entry is recorded with its
// reason and never aborts the rest of the batch.

///|
/// The rules `rille audit` runs, with their default thresholds.
fn audit_rules() -> @audit.RuleSet raise @structural.RuleArgError {
  @audit.RuleSet::singleton(@structural.repeated_condition_text(min_length=8))
  .combine(@audit.RuleSet::singleton(@structural.deep_nesting(min_depth=2)))
  .combine(
    @audit.RuleSet::singleton(@structural.decision_density(min_decisions=10)),
  )
  .combine(@audit.RuleSet::singleton(@structural.similar_branch_shape()))
  .combine(@audit.RuleSet::singleton(@structural.similar_loop_shape()))
}

///|
/// Draws and audits every entry with one resolver. A `DrawError` for one
/// entry is recorded as a failed entry; the remaining entries still run.
fn run_audit_batch(
  workspace : @resolve.Workspace,
  entries : Array[@audit.BatchEntry],
  ruleset : @audit.RuleSet,
  producer : @graph.Producer,
  provenance : @audit.SourceProvenance,
) -> @audit.AuditBatch {
  let resolver = @resolve.Resolver::new(workspace)
  let results = []
  for entry in entries {
    let full = if entry.package_path == "" {
      workspace.module_name
    } else {
      workspace.module_name + "/" + entry.package_path
    }
    let outcome : @audit.EntryOutcome = try
      @walk.draw_with(
        resolver,
        package_path=full,
        entry=entry.entry,
        depth=entry.depth,
      )
    catch {
      e => Failed(reason="\{e}")
    } noraise {
      graph => {
        let subject = @audit.Subject::new(graph, producer)
        Run(subject, ruleset.run(subject))
      }
    }
    results.push(@audit.EntryAudit::new(entry~, outcome~))
  }
  @audit.AuditBatch::new(
    producer~,
    provenance~,
    module_name=workspace.module_name,
    target=workspace.target,
    entries=results,
  )
}

///|
/// `rille audit`: the `rille.audit/1` document of the entries.
fn run_audit(
  module_root : String,
  package_path : String,
  entries : Array[String],
  depth : Int32,
  target : String,
) -> String raise CliError {
  let workspace = module_workspace(module_root, package_path, target)
  let batch_entries = entries.map(entry => {
    @audit.BatchEntry::new(package_path~, entry~, depth~)
  })
  let rules = audit_rules() catch {
    e => raise Internal("structural rule: \{e}")
  }
  run_audit_batch(
    workspace,
    batch_entries,
    rules,
    producer(module_root),
    source_provenance(module_root),
  )
  .to_json()
  .stringify(indent=2) +
  "\n"
}
