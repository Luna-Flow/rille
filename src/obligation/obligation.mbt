// Rewrite plans: what a named rewrite of one structural finding would have to
// prove, evaluated against the evidence records a dataset already holds.
//
// A plan is a checklist, never a certificate. The obligation table belongs to
// the rewrite kind, not to the dataset, so a plan cannot be weakened by what
// happens to have been recorded; an obligation with no record that states the
// same proposition is `missing`, which is not `unknown` and certainly not
// `proven`. The plan's `transformation_correctness` is `unknown` even when
// every obligation holds, because an obligation that holds is not a rewrite
// that was performed and checked.

///|
using @frame {json_field, json_string_field}

///|
/// A named rewrite. Each kind names the structural rules that can produce it
/// and one static obligation table: the conditions a proof of that rewrite
/// would have to establish. The table depends on the kind alone, never on what
/// a dataset happens to have recorded.
pub(all) enum RewriteKind {
  RemoveRepeatedCondition
  HoistCondition
  MergeBranches
  ExtractFunction
  FuseLoops
  CacheValue
  RemoveUnreachableBranch
}

///|
pub fn RewriteKind::name(self : RewriteKind) -> String {
  match self {
    RemoveRepeatedCondition => "remove_repeated_condition"
    HoistCondition => "hoist_condition"
    MergeBranches => "merge_branches"
    ExtractFunction => "extract_function"
    FuseLoops => "fuse_loops"
    CacheValue => "cache_value"
    RemoveUnreachableBranch => "remove_unreachable_branch"
  }
}

///|
pub fn RewriteKind::intent(self : RewriteKind) -> String {
  match self {
    RemoveRepeatedCondition =>
      "evaluate a condition that repeats textually at one named site instead of twice"
    HoistCondition =>
      "evaluate a repeated condition earlier and reuse its value"
    MergeBranches => "replace two branches of the same shape with one"
    ExtractFunction => "move a shared body into a function and call it"
    FuseLoops => "replace two loops of the same shape with one"
    CacheValue => "bind a repeated value once and reuse it"
    RemoveUnreachableBranch => "delete a branch whose path cannot be taken"
  }
}

///|
/// The canonical CLI string of a kind. Deprecated aliases are accepted by
/// `alias_of`, never reported as the kind's name.
pub fn RewriteKind::parse(text : String) -> RewriteKind? {
  match text {
    "remove_repeated_condition" => Some(RemoveRepeatedCondition)
    "hoist_condition" => Some(HoistCondition)
    "merge_branches" => Some(MergeBranches)
    "extract_function" => Some(ExtractFunction)
    "fuse_loops" => Some(FuseLoops)
    "cache_value" => Some(CacheValue)
    "remove_unreachable_branch" => Some(RemoveUnreachableBranch)
    _ => None
  }
}

///|
/// The three working-tree strings this branch published before the table was
/// completed. Each maps to the canonical kind that performs the same operation,
/// so a caller that used them keeps working; a plan reports the canonical name
/// and says an alias was used.
pub fn RewriteKind::alias_of(text : String) -> RewriteKind? {
  match text {
    "merge_repeated_condition" => Some(RemoveRepeatedCondition)
    "merge_similar_branches" => Some(MergeBranches)
    "merge_similar_loops" => Some(FuseLoops)
    _ => None
  }
}

///|
/// Every kind, in the order a reader should try them.
pub fn rewrite_kinds() -> Array[RewriteKind] {
  [
    RemoveRepeatedCondition,
    HoistCondition,
    MergeBranches,
    ExtractFunction,
    FuseLoops,
    CacheValue,
    RemoveUnreachableBranch,
  ]
}

///|
pub fn RewriteKind::names() -> Array[String] {
  rewrite_kinds().map(kind => kind.name())
}

///|
/// The structural rules this rewrite can be proposed for. A rule that is a
/// metric names no rewrite, so its list is empty.
pub fn RewriteKind::rules(self : RewriteKind) -> Array[String] {
  match self {
    RemoveRepeatedCondition | HoistCondition | CacheValue =>
      ["structural/repeated_condition_text"]
    MergeBranches => ["structural/similar_branch_shape"]
    ExtractFunction =>
      ["structural/similar_branch_shape", "structural/similar_loop_shape"]
    FuseLoops => ["structural/similar_loop_shape"]
    RemoveUnreachableBranch =>
      ["structural/repeated_condition_text", "structural/deep_nesting"]
  }
}

///|
/// The kinds that apply to one rule, possibly none: metrics such as decision
/// density produce no rewrite.
pub fn RewriteKind::for_rule(rule : String) -> Array[RewriteKind] {
  rewrite_kinds().filter(kind => kind.rules().contains(rule))
}

///|
/// What an obligation is about: the part of the code a proof has to cover. An
/// obligation about one exact site can never be discharged by a fact stated
/// about a whole candidate.
pub(all) enum ObligationSubject {
  /// Every exact site of the candidate.
  AllSites
  /// One pair of sites.
  Pair
  /// An interval between two sites.
  Interval
  /// One named site.
  ExactSite
  /// Depends on the concrete proposal, so no record can cover it before the
  /// proposal exists.
  ProposalDependent
}

///|
pub fn ObligationSubject::name(self : ObligationSubject) -> String {
  match self {
    AllSites => "all_sites"
    Pair => "pair"
    Interval => "interval"
    ExactSite => "exact_site"
    ProposalDependent => "proposal_dependent"
  }
}

///|
/// Every distinct obligation key of the table. The stable id of a row is
/// `<rewrite_kind>.<key>`.
#derive(Eq, Debug)
pub(all) enum ObligationKind {
  PredicateEquivalence
  PathExecutionPreserved
  ValueStabilityInterval
  EvaluationEffectsPreserved
  EvaluationOrderPreserved
  TargetPathCoverage
  EvaluationFrequencyPreserved
  ControlExitsPreserved
  BranchPathRelation
  BindingArgumentEquivalence
  ObservableEffectsPreserved
  ResultEquivalence
  FreeCapturedBindingsPreserved
  OwnershipAliasingPreserved
  RaiseEffectPropagationPreserved
  IterationDomainEquivalence
  DependencyAliasFreedom
  ExceptionBehaviorPreserved
  ObservableOrderPreserved
  ReferentialTransparency
  LifetimeOwnershipPreserved
  MemoryCostContract
  PathUnsatisfiable
  ReachableBehaviorPreserved
  ReachableEffectsPreserved
  DomainCoverage
}

///|
pub fn ObligationKind::key(self : ObligationKind) -> String {
  match self {
    PredicateEquivalence => "predicate_equivalence"
    PathExecutionPreserved => "path_execution_preserved"
    ValueStabilityInterval => "value_stability_interval"
    EvaluationEffectsPreserved => "evaluation_effects_preserved"
    EvaluationOrderPreserved => "evaluation_order_preserved"
    TargetPathCoverage => "target_path_coverage"
    EvaluationFrequencyPreserved => "evaluation_frequency_preserved"
    ControlExitsPreserved => "control_exits_preserved"
    BranchPathRelation => "branch_path_relation"
    BindingArgumentEquivalence => "binding_argument_equivalence"
    ObservableEffectsPreserved => "observable_effects_preserved"
    ResultEquivalence => "result_equivalence"
    FreeCapturedBindingsPreserved => "free_captured_bindings_preserved"
    OwnershipAliasingPreserved => "ownership_aliasing_preserved"
    RaiseEffectPropagationPreserved => "raise_effect_propagation_preserved"
    IterationDomainEquivalence => "iteration_domain_equivalence"
    DependencyAliasFreedom => "dependency_alias_freedom"
    ExceptionBehaviorPreserved => "exception_behavior_preserved"
    ObservableOrderPreserved => "observable_order_preserved"
    ReferentialTransparency => "referential_transparency"
    LifetimeOwnershipPreserved => "lifetime_ownership_preserved"
    MemoryCostContract => "memory_cost_contract"
    PathUnsatisfiable => "path_unsatisfiable"
    ReachableBehaviorPreserved => "reachable_behavior_preserved"
    ReachableEffectsPreserved => "reachable_effects_preserved"
    DomainCoverage => "domain_coverage"
  }
}

///|
/// Strict decode of a key; any other text is `None`.
pub fn ObligationKind::parse(text : String) -> ObligationKind? {
  match text {
    "predicate_equivalence" => Some(PredicateEquivalence)
    "path_execution_preserved" => Some(PathExecutionPreserved)
    "value_stability_interval" => Some(ValueStabilityInterval)
    "evaluation_effects_preserved" => Some(EvaluationEffectsPreserved)
    "evaluation_order_preserved" => Some(EvaluationOrderPreserved)
    "target_path_coverage" => Some(TargetPathCoverage)
    "evaluation_frequency_preserved" => Some(EvaluationFrequencyPreserved)
    "control_exits_preserved" => Some(ControlExitsPreserved)
    "branch_path_relation" => Some(BranchPathRelation)
    "binding_argument_equivalence" => Some(BindingArgumentEquivalence)
    "observable_effects_preserved" => Some(ObservableEffectsPreserved)
    "result_equivalence" => Some(ResultEquivalence)
    "free_captured_bindings_preserved" => Some(FreeCapturedBindingsPreserved)
    "ownership_aliasing_preserved" => Some(OwnershipAliasingPreserved)
    "raise_effect_propagation_preserved" =>
      Some(RaiseEffectPropagationPreserved)
    "iteration_domain_equivalence" => Some(IterationDomainEquivalence)
    "dependency_alias_freedom" => Some(DependencyAliasFreedom)
    "exception_behavior_preserved" => Some(ExceptionBehaviorPreserved)
    "observable_order_preserved" => Some(ObservableOrderPreserved)
    "referential_transparency" => Some(ReferentialTransparency)
    "lifetime_ownership_preserved" => Some(LifetimeOwnershipPreserved)
    "memory_cost_contract" => Some(MemoryCostContract)
    "path_unsatisfiable" => Some(PathUnsatisfiable)
    "reachable_behavior_preserved" => Some(ReachableBehaviorPreserved)
    "reachable_effects_preserved" => Some(ReachableEffectsPreserved)
    "domain_coverage" => Some(DomainCoverage)
    _ => None
  }
}

///|
pub fn obligation_kinds() -> Array[ObligationKind] {
  [
    PredicateEquivalence,
    PathExecutionPreserved,
    ValueStabilityInterval,
    EvaluationEffectsPreserved,
    EvaluationOrderPreserved,
    TargetPathCoverage,
    EvaluationFrequencyPreserved,
    ControlExitsPreserved,
    BranchPathRelation,
    BindingArgumentEquivalence,
    ObservableEffectsPreserved,
    ResultEquivalence,
    FreeCapturedBindingsPreserved,
    OwnershipAliasingPreserved,
    RaiseEffectPropagationPreserved,
    IterationDomainEquivalence,
    DependencyAliasFreedom,
    ExceptionBehaviorPreserved,
    ObservableOrderPreserved,
    ReferentialTransparency,
    LifetimeOwnershipPreserved,
    MemoryCostContract,
    PathUnsatisfiable,
    ReachableBehaviorPreserved,
    ReachableEffectsPreserved,
    DomainCoverage,
  ]
}

///|
/// One obligation of a plan. `proposition` names the analyzer proposition that
/// may discharge it, or is empty when no record of this release can: such an
/// obligation is `missing` and names the independent oracle a caller needs.
pub struct Obligation {
  kind : ObligationKind
  proposition : String
  subject : ObligationSubject
  requires : String
  oracle : String
}

///|
pub fn Obligation::key(self : Obligation) -> String {
  self.kind.key()
}

///|
pub fn Obligation::kind(self : Obligation) -> ObligationKind {
  self.kind
}

///|
pub fn Obligation::proposition(self : Obligation) -> String {
  self.proposition
}

///|
pub fn Obligation::subject(self : Obligation) -> ObligationSubject {
  self.subject
}

///|
pub fn Obligation::requires(self : Obligation) -> String {
  self.requires
}

///|
pub fn Obligation::oracle(self : Obligation) -> String {
  self.oracle
}

///|
fn row(
  key : String,
  proposition : String,
  subject : ObligationSubject,
  requires : String,
  oracle : String,
) -> Obligation {
  let kind = match ObligationKind::parse(key) {
    Some(kind) => kind
    None => abort("unknown obligation key " + key)
  }
  { kind, proposition, subject, requires, oracle, }
}

///|
/// The static table of a kind, in the order a reader works through it.
///
/// Only two obligations name an analyzer proposition today — the global
/// `predicate_equivalence` and the exact-site `path_unsatisfiable` — because
/// those are the only two the analyzer can state. Every other row is still
/// required: it is reported as `missing` with the independent oracle it needs,
/// never dropped because it happens to be unavailable.
pub fn RewriteKind::obligations(self : RewriteKind) -> Array[Obligation] {
  match self {
    RemoveRepeatedCondition =>
      [
        row(
          "predicate_equivalence",
          "predicate_equivalence",
          AllSites,
          "the repeated occurrences must accept exactly the same inputs in one finite Boolean model",
          "exhaustive finite Boolean enumeration of both sites under one model",
        ),
        row(
          "path_execution_preserved",
          "",
          AllSites,
          "removing one occurrence must not delete a reachable evaluation of the condition",
          "differential test over both paths, or an independent path analysis",
        ),
        row(
          "value_stability_interval",
          "",
          Interval,
          "no assignment, loop join or unknown call may change a referenced value between the occurrences",
          "reaching-definition analysis over the interval, or a differential test",
        ),
        row(
          "evaluation_effects_preserved",
          "",
          AllSites,
          "the condition must have no effect whose count changes when one occurrence is removed",
          "effect inspection of the condition, or a differential test",
        ),
        row(
          "evaluation_order_preserved",
          "",
          ProposalDependent,
          "the surviving evaluation must not reorder observable effects",
          "differential test against an unmodified reference build",
        ),
      ]
    HoistCondition =>
      [
        row(
          "target_path_coverage",
          "",
          AllSites,
          "the hoisted site must execute on every path that reached either original site",
          "path coverage argument or a differential test on both paths",
        ),
        row(
          "evaluation_frequency_preserved",
          "",
          Interval,
          "the hoisted evaluation must happen as often as the original ones did",
          "instrumented count comparison, not a region-kind observation",
        ),
        row(
          "evaluation_order_preserved",
          "",
          ProposalDependent,
          "hoisting must not move the evaluation across an effect it now observes earlier",
          "differential test against an unmodified reference build",
        ),
        row(
          "value_stability_interval",
          "",
          Interval,
          "every referenced value must be stable between the new and the old evaluation point",
          "reaching-definition analysis over the interval, or a differential test",
        ),
        row(
          "evaluation_effects_preserved",
          "",
          AllSites,
          "the condition's effects must be unchanged in kind and count",
          "effect inspection, or a differential test",
        ),
        row(
          "control_exits_preserved",
          "",
          AllSites,
          "no return, raise or break may now escape from a different point",
          "control-flow review plus a differential test on every exit",
        ),
      ]
    MergeBranches =>
      [
        row(
          "branch_path_relation",
          "",
          Pair,
          "the two branches must be reachable under the same condition set, or one must subsume the other",
          "path relation argument, not a shape comparison",
        ),
        row(
          "binding_argument_equivalence",
          "",
          Pair,
          "for every shared expression, equal bindings must hold equal values",
          "source review plus a differential test on differing bindings",
        ),
        row(
          "observable_effects_preserved",
          "",
          AllSites,
          "the merged branch must perform the same observable effects",
          "effect inspection, then a differential test",
        ),
        row(
          "evaluation_order_preserved",
          "",
          ProposalDependent,
          "merging must not reorder effects between the branches",
          "differential test against an unmodified reference build",
        ),
        row(
          "result_equivalence",
          "",
          Pair,
          "both branches must produce the same result value on their shared inputs",
          "exhaustive or representative differential test",
        ),
        row(
          "control_exits_preserved",
          "",
          AllSites,
          "return, raise and break must leave from the same logical point",
          "control-flow review plus a differential test on every exit",
        ),
      ]
    ExtractFunction =>
      [
        row(
          "free_captured_bindings_preserved",
          "",
          AllSites,
          "every free or captured binding must be passed explicitly and keep its value",
          "binding inventory of the extracted body, reviewed against the call",
        ),
        row(
          "ownership_aliasing_preserved",
          "",
          AllSites,
          "ownership and aliasing of the moved values must not change",
          "ownership review of the moved values, not an effect-category comparison",
        ),
        row(
          "control_exits_preserved",
          "",
          AllSites,
          "a return or break inside the extracted body must either be impossible or become explicit",
          "control-flow review plus a differential test on every exit",
        ),
        row(
          "raise_effect_propagation_preserved",
          "",
          AllSites,
          "an error raised in the body must reach the same handler",
          "error-path test for every raise site",
        ),
        row(
          "evaluation_order_preserved",
          "",
          ProposalDependent,
          "call arguments must be evaluated in an order that keeps observable effects",
          "differential test against an unmodified reference build",
        ),
      ]
    FuseLoops =>
      [
        row(
          "iteration_domain_equivalence",
          "",
          Pair,
          "both loops must iterate over the same domain, including bounds and empty ranges",
          "boundary and empty-range tests on both loops",
        ),
        row(
          "dependency_alias_freedom",
          "",
          Pair,
          "the two bodies must not depend on or alias each other's state",
          "dependency review plus a differential test on interleaved state",
        ),
        row(
          "control_exits_preserved",
          "",
          AllSites,
          "break, continue and return must keep their targets",
          "control-flow review plus a differential test on every exit",
        ),
        row(
          "exception_behavior_preserved",
          "",
          AllSites,
          "an exception must leave the loop from the same position and with the same state",
          "error-path test for every raise site",
        ),
        row(
          "observable_order_preserved",
          "",
          ProposalDependent,
          "the interleaving of the two bodies must not change observable order",
          "differential test against an unmodified reference build",
        ),
      ]
    CacheValue =>
      [
        row(
          "referential_transparency",
          "",
          ProposalDependent,
          "the cached expression must be a pure function of values that do not change for the cache lifetime",
          "purity argument for the expression, then a differential test",
        ),
        row(
          "value_stability_interval",
          "",
          Interval,
          "no referenced value may change while the cached value is reused",
          "reaching-definition analysis over the interval",
        ),
        row(
          "lifetime_ownership_preserved",
          "",
          AllSites,
          "the cached value must not outlive its inputs or be aliased where it was copied",
          "ownership review of the cached value",
        ),
        row(
          "evaluation_frequency_preserved",
          "",
          Interval,
          "evaluation count must change only in the intended direction",
          "instrumented count comparison, never a region-kind observation",
        ),
        row(
          "memory_cost_contract",
          "",
          ProposalDependent,
          "the added storage must be justified by a measured cost, not assumed",
          "paired measurement of memory and time, or an explicit statement that none was taken",
        ),
      ]
    RemoveUnreachableBranch =>
      [
        row(
          "path_unsatisfiable",
          "path_unsatisfiable",
          ExactSite,
          "the path reaching the branch must be unsatisfiable in one recorded model",
          "finite Boolean enumeration of the recorded path for that exact site",
        ),
        row(
          "reachable_behavior_preserved",
          "",
          ExactSite,
          "the behaviour of every still-reachable path must be unchanged",
          "differential test over the remaining paths",
        ),
        row(
          "reachable_effects_preserved",
          "",
          ExactSite,
          "the effects of every still-reachable path must be unchanged",
          "effect inspection plus a differential test",
        ),
        row(
          "domain_coverage",
          "",
          AllSites,
          "the unsatisfiability argument must cover the whole input domain of the branch, not a sample",
          "argument over the full finite domain, or an explicit statement that it is partial",
        ),
      ]
  }
}

///|
/// What one obligation is worth after reading the records.
#derive(Eq)
pub(all) enum ObligationStatus {
  /// A record states the same proposition and establishes it.
  Proven
  /// A record states the same proposition and refutes it: the rewrite is
  /// blocked, not merely unproven.
  Refuted
  /// A record states the same proposition but establishes nothing, or the
  /// records disagree about it.
  Unknown
  /// No record states this proposition at all. This is not `unknown`: the
  /// question was never asked of this dataset.
  Missing
}

///|
pub fn ObligationStatus::text(self : ObligationStatus) -> String {
  match self {
    Proven => "proven"
    Refuted => "refuted"
    Unknown => "unknown"
    Missing => "missing"
  }
}

///|
/// The aggregate of a plan. It is deliberately not a `Judgment`: none of these
/// says that a rewrite is correct.
pub(all) enum PlanStatus {
  /// At least one obligation is refuted: do not propose the rewrite.
  Blocked
  /// Nothing is refuted, but at least one obligation is unknown or missing.
  Incomplete
  /// Every obligation has a proven record. The rewrite is still not certified.
  ObligationsMet
}

///|
pub fn PlanStatus::text(self : PlanStatus) -> String {
  match self {
    Blocked => "blocked"
    Incomplete => "incomplete"
    ObligationsMet => "obligations_met"
  }
}

///|
/// Why a plan could not be built.
pub(all) suberror ObligationError {
  /// The rewrite kind does not apply to the candidate's rule. `applies` is
  /// empty when the rule names no rewrite at all.
  KindNotApplicable(kind~ : String, rule~ : String, applies~ : Array[String])
  /// The candidate record is unusable.
  MalformedCandidate(message~ : String)
  /// The response cannot fit the requested byte budget.
  BudgetTooSmall(message~ : String)
  /// The evidence set belongs to another candidate than the one planned.
  EvidenceMismatch(message~ : String)
  /// `--site` names no site of the candidate, more than one, or is given for a
  /// kind that has no exact-site obligation.
  SiteNotResolved(message~ : String)
}

///|
pub impl Show for ObligationError with fn output(self, logger) {
  match self {
    KindNotApplicable(kind~, rule~, applies~) =>
      if applies.length() == 0 {
        logger.write_string(
          "rewrite kind \{kind} does not apply: rule \{rule} is a metric and names no rewrite",
        )
      } else {
        logger.write_string(
          "rewrite kind \{kind} does not apply to rule \{rule}; it takes " +
          applies.join(", "),
        )
      }
    MalformedCandidate(message~) => logger.write_string(message)
    EvidenceMismatch(message~) => logger.write_string(message)
    SiteNotResolved(message~) => logger.write_string(message)
    BudgetTooSmall(message~) =>
      logger.write_string("budget too small: \{message}")
  }
}

///|
fn require(candidate : Json, key : String) -> String raise ObligationError {
  match json_string_field(candidate, key) {
    Some(text) => text
    None =>
      raise MalformedCandidate(
        message="the candidate record has no string `\{key}`",
      )
  }
}

///|
/// The semantic model versions whose global predicate records are exact
/// universals over every candidate site. `semantic-local/2` decided equality on
/// the sites' paths and `semantic-local/3` could omit unsupported sites, so
/// their records stay readable but can never discharge an obligation.
let corrected_semantic_versions : Array[String] = ["semantic-local/4"]

///|
fn legacy_predicate_note(semantic_version : String) -> String {
  if semantic_version == "semantic-local/2" {
    "legacy_path_qualified_semantics: semantic-local/2 decided predicate equivalence on the sites' paths, so its record is not a global equivalence proof"
  } else if semantic_version == "semantic-local/3" {
    "legacy_incomplete_site_quantification: semantic-local/3 could omit unsupported sites from the universal; rescan with semantic-local/4"
  } else {
    "unrecognized_semantic_model: \{semantic_version} is not a corrected global model; rescan with semantic-local/4"
  }
}

///|
/// What one plan is bound to: the dataset's analysis identity, and the one
/// exact site a caller named.
priv struct PlanScope {
  semantic_version : String
  source_snapshot : String
  target : String
  site : String?
}

///|
/// What one record may say about one obligation, after its subject, model and
/// identity were checked. Nothing else ever reaches a status.
priv enum Admission {
  /// The record proves the obligation's proposition over its exact subject.
  Proof(model~ : String)
  /// The record refutes it with a witness over its exact subject.
  Refutation(model~ : String, detail~ : String)
  /// The record is about this obligation's subject but establishes nothing,
  /// or cannot be admitted as machine evidence; the reason says which.
  Undecided(reason~ : String)
  /// The record is about another subject (another exact site).
  NotApplicable
}

///|
/// The model checks every semantic proof needs: a model is named, it is a
/// program model of this exact snapshot and target, of the finite Bool kind,
/// produced by a corrected semantic version, and the record states exactly the
/// model's assumptions.
fn model_admissible(
  record : @dataset.CandidateEvidence,
  scope : PlanScope,
) -> Result[String, String] {
  // The dataset as a whole must come from a corrected model version.
  if !corrected_semantic_versions.contains(scope.semantic_version) {
    return Err(legacy_predicate_note(scope.semantic_version))
  }
  let id = match record.model_id() {
    Some(id) => id
    None =>
      return Err(
        "the record states no model, so a syntactic observation cannot discharge a semantic obligation",
      )
  }
  let (kind, version, declaration) = match record.model_identity() {
    Some(
      Program(
        source_snapshot_id~,
        target~,
        kind~,
        semantic_version~,
        declaration~,
        ..
      ),
    ) => {
      if source_snapshot_id != scope.source_snapshot || target != scope.target {
        return Err(
          "foreign_model: the record's model belongs to another snapshot or target",
        )
      }
      (kind, semantic_version, declaration)
    }
    Some(Abstract(_)) =>
      return Err(
        "abstract_model: an abstract model is not a model of this program, so it cannot discharge an obligation",
      )
    None =>
      return Err(
        "the record's model identity was not decoded, so it cannot discharge an obligation",
      )
  }
  if kind != "immutable_bool_parameters" || record.model_kind() != Some(kind) {
    return Err("the record's model is not the finite Boolean program model")
  }
  if !corrected_semantic_versions.contains(version) {
    return Err(legacy_predicate_note(version))
  }
  // The model must be the model of every site the record speaks about: the
  // whole site set of a universal, both sites of a witness pair, the one site
  // of a path fact. A site without a resolved declaration has no model.
  match record.subject() {
    Some(subject) =>
      for site in subject.sites() {
        match site.declaration() {
          Some(owner) if owner.model_declaration() == declaration => ()
          Some(_) =>
            return Err(
              "foreign_declaration: the record's model belongs to another declaration than one of its sites",
            )
          None =>
            return Err(
              "unresolved_declaration: a site of the record has no resolved declaration, so no model owns it",
            )
        }
      }
    None => return Err("the record has no typed subject")
  }
  let stated = record.assumptions()
  let model_assumptions = record.model_assumptions()
  if model_assumptions.length() == 0 || stated != model_assumptions {
    return Err(
      "incompatible_assumptions: the record's assumptions are not exactly its model's",
    )
  }
  Ok(id)
}

///|
/// Admits one record for one obligation. The subject decides applicability;
/// the judgment, model and witness decide what it may say.
fn admit(
  obligation : Obligation,
  record : @dataset.CandidateEvidence,
  scope : PlanScope,
) -> Admission {
  let subject = match record.subject() {
    Some(subject) => subject
    None =>
      return Undecided(
        reason="the record has no typed subject (an older dataset); it is an observation, not a scoped proof",
      )
  }
  match obligation.subject() {
    AllSites =>
      // A universal over every site: proven only over the full site set, and
      // refuted only by a witness pair of the candidate's own sites.
      match (record.judgment(), subject.scope()) {
        ("proven", AllSites) =>
          match model_admissible(record, scope) {
            Ok(model) => Proof(model~)
            Err(reason) => Undecided(reason~)
          }
        ("refuted", SitePair) => {
          if record.counterexample().length() == 0 {
            return Undecided(reason="the refutation carries no witness")
          }
          match model_admissible(record, scope) {
            Ok(model) => Refutation(model~, detail=record.detail())
            Err(reason) => Undecided(reason~)
          }
        }
        ("unknown", _) => Undecided(reason=record.detail())
        _ =>
          Undecided(
            reason="the record's subject (" +
              subject.scope().text() +
              ") does not match a universal over every site",
          )
      }
    ExactSite => {
      let site = match scope.site {
        Some(site) => site
        None =>
          return Undecided(
            reason="specific_site_required: this obligation is about one exact site and no --site was given",
          )
      }
      let sites = subject.sites()
      if subject.scope() != ExactSite ||
        sites.length() != 1 ||
        sites[0].text() != site {
        return NotApplicable
      }
      match subject.path() {
        Some(path) if path.formula() is Some(_) => ()
        _ => return Undecided(reason="the site's path premise is unavailable")
      }
      match record.judgment() {
        "proven" =>
          match model_admissible(record, scope) {
            Ok(model) => Proof(model~)
            Err(reason) => Undecided(reason~)
          }
        "refuted" =>
          match model_admissible(record, scope) {
            Ok(model) => Refutation(model~, detail=record.detail())
            Err(reason) => Undecided(reason~)
          }
        _ => Undecided(reason=record.detail())
      }
    }
    // No analyzer record states a pair, interval or proposal obligation.
    _ => NotApplicable
  }
}

///|
/// Why an obligation ended up at its status. The reason is part of the output:
/// an obligation is never reported `unknown` without saying what is missing.
fn discharge(
  obligation : Obligation,
  records : Array[@dataset.CandidateEvidence],
  scope : PlanScope,
) -> (ObligationStatus, String) {
  let proposition = obligation.proposition()
  if proposition == "" {
    match obligation.subject() {
      Interval | ProposalDependent =>
        return (
          Unknown,
          "proposal_scope_missing: this obligation depends on a concrete proposal (target location or interval) that a generic plan does not have; it needs the independent oracle named here",
        )
      _ =>
        return (
          Missing,
          "no analyzer record in this release states this obligation; it needs the independent oracle named here",
        )
    }
  }
  let matching = records_of(proposition, records)
  if matching.length() == 0 {
    return (Missing, "no record states " + proposition)
  }
  let proofs : Array[String] = []
  let refutations : Array[(String, String)] = []
  let undecided : Array[String] = []
  for record in matching {
    match admit(obligation, record, scope) {
      Proof(model~) => if !proofs.contains(model) { proofs.push(model) }
      Refutation(model~, detail~) => refutations.push((model, detail))
      Undecided(reason~) => undecided.push(reason)
      NotApplicable => ()
    }
  }
  if refutations.length() > 0 {
    // A witness refutes this exact necessary proposition; a proof elsewhere
    // does not cancel it, but the conflict is reported.
    let note = if proofs.length() > 0 {
      "conflict: a record proves and another refutes this proposition; the witness wins: "
    } else {
      ""
    }
    return (Refuted, note + refutations[0].1)
  }
  if proofs.length() > 1 {
    return (
      Unknown,
      "conflict: proofs under different models never combine into one proof",
    )
  }
  if proofs.length() == 1 {
    if undecided.length() > 0 {
      return (
        Unknown,
        "conflict: another record about the same subject does not establish the proposition: " +
        undecided[0],
      )
    }
    return (
      Proven,
      "a record proves the proposition over its exact subject under one program model",
    )
  }
  if undecided.length() > 0 {
    return (Unknown, undecided[0])
  }
  match obligation.subject() {
    ExactSite =>
      (Missing, "no record states " + proposition + " for this exact site")
    _ => (Unknown, "no record establishes the proposition")
  }
}

///|
/// The exact site references a candidate carries, for a plan that is asked to
/// talk about one site.
fn site_refs(candidate : Json) -> Array[String] {
  let out : Array[String] = []
  match json_field(candidate, "sites") {
    Some(Json::Array(items)) =>
      for item in items {
        match json_string_field(item, "site") {
          Some(text) => out.push(text)
          None => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// The records that state one proposition, in file order.
fn records_of(
  proposition : String,
  records : Array[@dataset.CandidateEvidence],
) -> Array[@dataset.CandidateEvidence] {
  records.filter(record => record.proposition() == proposition)
}

///|
/// The position of `value` in `values`.
fn index_in(values : Array[String], value : String) -> Int32? {
  let mut i = 0
  while i < values.length() {
    if values[i] == value {
      return Some(i)
    }
    i += 1
  }
  None
}

///|
/// The index of a record's model in the plan's model list, registering it the
/// first time it appears. A model id is long and usually shared by every
/// record of a candidate, so it is written once instead of once per row.
fn model_index(
  models : Array[String],
  model_details : Array[Json],
  record : @dataset.CandidateEvidence,
) -> Int32? {
  match record.model_id() {
    None => None
    Some(id) =>
      match index_in(models, id) {
        Some(index) => Some(index)
        None => {
          models.push(id)
          let m : Map[String, Json] = Map([])
          m["id"] = Json::string(id)
          m["kind"] = match record.model_kind() {
            Some(kind) => Json::string(kind)
            None => Json::null()
          }
          m["assumptions"] = Json::array(
            record.model_assumptions().map(Json::string),
          )
          model_details.push(Json::object(m))
          Some(models.length() - 1)
        }
      }
  }
}

///|
fn evidence_json(
  record : @dataset.CandidateEvidence,
  models : Array[String],
  model_details : Array[Json],
) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(record.id())
  m["judgment"] = Json::string(record.judgment())
  m["necessary"] = Json::boolean(record.necessary())
  m["verification_method"] = Json::string(record.verification_method())
  m["detail"] = Json::string(record.detail())
  m["model"] = match model_index(models, model_details, record) {
    Some(index) => Json::number(index.to_double())
    None => Json::null()
  }
  // The scope the record speaks about, so a reader sees why it applied.
  m["subject"] = match record.subject() {
    Some(subject) => {
      let sm : Map[String, Json] = Map([])
      sm["scope"] = Json::string(subject.scope().text())
      sm["sites"] = Json::array(
        subject.sites().map(site => Json::string(site.text())),
      )
      Json::object(sm)
    }
    None => Json::null()
  }
  Json::object(m)
}

///|
fn count_of(
  obligations : Array[(ObligationStatus, Json)],
  status : ObligationStatus,
) -> Int32 {
  obligations.filter(item => item.0 == status).length()
}

///|
/// One `rille.obligations/1` plan for one candidate and one rewrite kind.
///
/// The evidence is the set the dataset reader validated for this candidate:
/// a hand-built record can never reach a plan, and a set read for another
/// candidate is refused. Every obligation is evaluated against records that
/// state the same proposition about the same exact subject, under a program
/// model of this analysis, and nothing else.
pub fn plan(
  kind~ : RewriteKind,
  candidate~ : Json,
  evidence~ : @dataset.EvidenceSet,
  site~ : String? = None,
  alias_text~ : String = "",
) -> Json raise ObligationError {
  let id = require(candidate, "id")
  if evidence.candidate() != id {
    raise EvidenceMismatch(
      message="the evidence set belongs to candidate \{evidence.candidate()}, not \{id}",
    )
  }
  plan_records(
    kind~,
    candidate~,
    records=evidence.records(),
    dataset=evidence.dataset(),
    semantic_version=evidence.semantic_version(),
    source_snapshot=evidence.source_snapshot(),
    target=evidence.target(),
    site~,
    alias_text~,
  )
}

///|
/// The plan over records already bound to `candidate`. Private: only `plan`,
/// which takes a validated set, and this package's tests call it.
fn plan_records(
  kind~ : RewriteKind,
  candidate~ : Json,
  records~ : Array[@dataset.CandidateEvidence],
  dataset~ : String,
  semantic_version~ : String = "",
  source_snapshot~ : String = "",
  target~ : String = "",
  site~ : String? = None,
  alias_text~ : String = "",
) -> Json raise ObligationError {
  let id = require(candidate, "id")
  let rule = require(candidate, "rule")
  let summary = match json_string_field(candidate, "summary") {
    Some(text) => text
    None => ""
  }
  if !kind.rules().contains(rule) {
    raise KindNotApplicable(
      kind=kind.name(),
      rule~,
      applies=RewriteKind::for_rule(rule).map(kind => kind.name()),
    )
  }
  let planned = kind.obligations()
  // A named site must be exactly one of the candidate's sites, and only a kind
  // with an exact-site obligation takes one.
  let available = site_refs(candidate)
  match site {
    Some(text) => {
      if !planned.iter().any(o => o.subject() is ExactSite) {
        raise SiteNotResolved(
          message="--site applies only to a kind with an exact-site obligation; \{kind.name()} has none",
        )
      }
      let count = available.filter(s => s == text).length()
      if count == 0 {
        raise SiteNotResolved(
          message="--site \{text} is not a site of candidate \{id}; available: " +
            available.join(", "),
        )
      }
      if count > 1 {
        raise SiteNotResolved(
          message="--site \{text} names more than one exact site of candidate \{id}",
        )
      }
    }
    None => ()
  }
  let scope : PlanScope = { semantic_version, source_snapshot, target, site, }
  let models : Array[String] = []
  let model_details : Array[Json] = []
  let rows : Array[(ObligationStatus, Json)] = []
  for obligation in planned {
    let (status, note) = discharge(obligation, records, scope)
    let matching = if obligation.proposition() == "" {
      []
    } else {
      records_of(obligation.proposition(), records).filter(record => {
        !(admit(obligation, record, scope) is NotApplicable)
      })
    }
    let m : Map[String, Json] = Map([])
    m["obligation"] = Json::string(kind.name() + "." + obligation.key())
    m["kind"] = Json::string(obligation.key())
    m["proposition"] = if obligation.proposition() == "" {
      Json::null()
    } else {
      Json::string(obligation.proposition())
    }
    m["subject"] = Json::string(obligation.subject().name())
    m["requires"] = Json::string(obligation.requires())
    m["required_oracle"] = Json::string(obligation.oracle())
    m["status"] = Json::string(status.text())
    m["reason"] = Json::string(note)
    m["evidence"] = Json::array(
      matching.map(record => evidence_json(record, models, model_details)),
    )
    rows.push((status, Json::object(m)))
  }
  let proven = count_of(rows, Proven)
  let refuted = count_of(rows, Refuted)
  let unknown = count_of(rows, Unknown)
  let missing = count_of(rows, Missing)
  // A necessary record the table does not plan, and that is not proven, has
  // unresolved relevance: it keeps the plan from being complete.
  let open_unplanned = records
    .filter(record => {
      record.necessary() &&
      !planned.iter().any(o => o.proposition() == record.proposition()) &&
      record.judgment() != "proven"
    })
    .length()
  let status : PlanStatus = if refuted > 0 {
    Blocked
  } else if unknown > 0 ||
    missing > 0 ||
    open_unplanned > 0 ||
    rows.length() == 0 {
    Incomplete
  } else {
    ObligationsMet
  }
  // A record the producer marked necessary whose proposition the table does not
  // plan is surfaced, never hidden: the plan may not silently drop an
  // obligation someone else already declared.
  let planned_propositions = planned.map(obligation => obligation.proposition())
  let unplanned : Array[Json] = []
  let mut unplanned_count = 0
  for record in records {
    if record.necessary() &&
      !planned_propositions.contains(record.proposition()) {
      unplanned_count += 1
      if unplanned.length() < 8 {
        let m : Map[String, Json] = Map([])
        m["id"] = Json::string(record.id())
        m["proposition"] = Json::string(record.proposition())
        m["judgment"] = Json::string(record.judgment())
        unplanned.push(Json::object(m))
      }
    }
  }
  // Observations: records that discharge nothing here but explain it. A
  // refuted reaching-definition correspondence is a conservative blocker for
  // a reuse proposal, never a proof that every rewrite fails.
  let reuse = kind is RemoveRepeatedCondition ||
    kind is HoistCondition ||
    kind is CacheValue
  let observations : Array[Json] = []
  let mut observation_count = 0
  for record in records {
    if record.necessary() ||
      planned.iter().any(o => o.proposition() == record.proposition()) {
      continue
    }
    observation_count += 1
    if observations.length() < 16 {
      let m : Map[String, Json] = Map([])
      m["id"] = Json::string(record.id())
      m["proposition"] = Json::string(record.proposition())
      m["judgment"] = Json::string(record.judgment())
      let blocker = reuse &&
        record.proposition() == "same_reaching_definition" &&
        record.judgment() == "refuted"
      m["role"] = Json::string(
        if blocker {
          "conservative_blocker"
        } else {
          "observation"
        },
      )
      if blocker {
        m["reason"] = Json::string(
          "a referenced binding has a different reaching definition between the sites: reusing one evaluation is not justified by this analysis; this is not a proof that the values differ",
        )
      }
      observations.push(Json::object(m))
    }
  }
  let mut first_open : Obligation? = None
  let mut first_open_reason = ""
  for obligation in planned {
    if first_open is None {
      let (open_status, open_reason) = discharge(obligation, records, scope)
      if open_status is Missing || open_status is Unknown {
        first_open = Some(obligation)
        first_open_reason = open_reason
      }
    }
  }
  let next_action = match status {
    Blocked =>
      "a refuted obligation blocks the rewrite on this candidate: do not propose it; record what changed, or choose another candidate"
    Incomplete =>
      match first_open {
        Some(obligation) =>
          "obtain the oracle for " +
          obligation.key() +
          " (" +
          obligation.oracle() +
          "); " +
          first_open_reason
        None =>
          "record evidence for every obligation before proposing the rewrite"
      }
    ObligationsMet =>
      "every obligation has a record that establishes it; that still does not certify the rewrite: perform it and check the result with a named verifier"
  }
  let obligation_count : Map[String, Json] = Map([])
  obligation_count["total"] = Json::number(rows.length().to_double())
  obligation_count["proven"] = Json::number(proven.to_double())
  obligation_count["refuted"] = Json::number(refuted.to_double())
  obligation_count["unknown"] = Json::number(unknown.to_double())
  obligation_count["missing"] = Json::number(missing.to_double())
  let unplanned_json : Map[String, Json] = Map([])
  unplanned_json["count"] = Json::number(unplanned_count.to_double())
  unplanned_json["items"] = Json::array(unplanned)
  let candidate_json : Map[String, Json] = Map([])
  candidate_json["id"] = Json::string(id)
  candidate_json["rule"] = Json::string(rule)
  candidate_json["summary"] = Json::string(summary)
  let rewrite_json : Map[String, Json] = Map([])
  rewrite_json["kind"] = Json::string(kind.name())
  if alias_text != "" {
    rewrite_json["alias"] = Json::string(alias_text)
    rewrite_json["alias_note"] = Json::string(
      "this string is a deprecated alias; the plan reports the canonical kind",
    )
  }
  rewrite_json["intent"] = Json::string(kind.intent())
  rewrite_json["rules"] = Json::array(kind.rules().map(Json::string))
  // What the rows are about, and which exact site a caller may name.
  let subject_json : Map[String, Json] = Map([])
  let needs_site = kind is RemoveUnreachableBranch
  subject_json["kind"] = Json::string(
    if needs_site {
      "exact_site"
    } else {
      "candidate"
    },
  )
  subject_json["requires_site"] = Json::boolean(needs_site)
  subject_json["site"] = match site {
    Some(text) => Json::string(text)
    None => Json::null()
  }
  subject_json["available_sites"] = Json::array(
    site_refs(candidate).map(Json::string),
  )
  let correctness : Map[String, Json] = Map([])
  correctness["judgment"] = Json::string("unknown")
  correctness["reason"] = Json::string(
    "a plan is not a transformation: it names what a rewrite of this kind would have to prove and certifies nothing",
  )
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.obligations/1")
  m["dataset"] = Json::string(dataset)
  m["candidate"] = Json::object(candidate_json)
  m["rewrite"] = Json::object(rewrite_json)
  m["subject"] = Json::object(subject_json)
  m["semantic_model_version"] = Json::string(semantic_version)
  m["obligations"] = Json::array(rows.map(row => row.1))
  // Model ids are referenced by index from each evidence row: one id is long
  // and usually shared, so writing it once keeps the document bounded.
  m["models"] = Json::array(model_details)
  let observation_json : Map[String, Json] = Map([])
  observation_json["count"] = Json::number(observation_count.to_double())
  observation_json["items"] = Json::array(observations)
  m["observations"] = Json::object(observation_json)
  m["counts"] = Json::object(obligation_count)
  m["status"] = Json::string(status.text())
  m["necessary_not_planned"] = Json::object(unplanned_json)
  m["transformation_correctness"] = Json::object(correctness)
  m["certifies_transformation"] = Json::boolean(false)
  m["noncertification"] = Json::string(
    "a plan is a checklist of required obligations, not a proof of a rewrite: it never certifies a transformation, and obligations_met is not correctness",
  )
  m["next_action"] = Json::string(next_action)
  Json::object(m)
}

///|
/// The final byte check of an obligations response: the budget covers the exact
/// serialized UTF-8 of the document plus the newline the CLI prints, the same
/// rule `inspect` follows. A response that cannot fit is an error, never a
/// silently truncated plan.
pub fn check_budget(
  document : Json,
  max_output_bytes : Int32?,
) -> Json raise ObligationError {
  match max_output_bytes {
    None => document
    Some(budget) =>
      if @dataset.utf8_length(document.stringify()) + 1 <= budget {
        document
      } else {
        raise BudgetTooSmall(
          message="the obligations response does not fit max_output_bytes=" +
            budget.to_string(),
        )
      }
  }
}
