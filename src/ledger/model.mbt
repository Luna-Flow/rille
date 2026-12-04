// The investigation ledger: an append-only chain of claims, evidence,
// decisions and investigation annotations, stored next to an immutable
// analysis dataset and replayed into state.
//
// The ledger depends on the dataset (its identities and validation rules),
// never the other way round, and it never writes to the dataset.

///|
/// A ledger problem: the chain, a reference, a path, or the encoding.
pub(all) suberror LedgerError {
  InvalidLedger(message~ : String)
  SchemaMismatch(message~ : String)
  StaleDataset(message~ : String)
  ChainBroken(message~ : String, seq~ : Int32)
  UnknownReference(message~ : String)
  ExistingDestination(path~ : String)
  NotFound(message~ : String)
  UnsafePath(message~ : String)
  BudgetTooSmall(message~ : String)
  IncompleteWrite(path~ : String)
}

///|
pub impl Show for LedgerError with fn output(self, logger) {
  match self {
    InvalidLedger(message~) => logger.write_string("invalid ledger: \{message}")
    SchemaMismatch(message~) =>
      logger.write_string("schema mismatch: \{message}")
    StaleDataset(message~) => logger.write_string("stale dataset: \{message}")
    ChainBroken(message~, seq~) =>
      logger.write_string("broken event chain at \{seq}: \{message}")
    UnknownReference(message~) =>
      logger.write_string("unknown reference: \{message}")
    ExistingDestination(path~) =>
      logger.write_string("the destination already exists: \{path}")
    NotFound(message~) => logger.write_string("not found: \{message}")
    UnsafePath(message~) => logger.write_string("unsafe path: \{message}")
    BudgetTooSmall(message~) =>
      logger.write_string("budget too small: \{message}")
    IncompleteWrite(path~) =>
      logger.write_string(
        "incomplete ledger write at \{path}; the ledger is not repaired automatically",
      )
  }
}

///|
/// Where a candidate stands in the investigation. An absent annotation means
/// `unexamined`; nothing else is inferred.
#derive(Eq, Debug)
pub(all) enum InvestigationState {
  Unexamined
  Investigating
  Deferred
  Examined
}

///|
pub fn InvestigationState::text(self : InvestigationState) -> String {
  match self {
    Unexamined => "unexamined"
    Investigating => "investigating"
    Deferred => "deferred"
    Examined => "examined"
  }
}

///|
pub fn InvestigationState::parse(text : String) -> InvestigationState? {
  match text {
    "unexamined" => Some(Unexamined)
    "investigating" => Some(Investigating)
    "deferred" => Some(Deferred)
    "examined" => Some(Examined)
    _ => None
  }
}

///|
/// The judgment of a submitted claim. `proven` means reviewed under the
/// claim's own assumptions, never machine-certified.
#derive(Eq, Debug)
pub(all) enum ClaimJudgment {
  Unknown
  Proven
  Refuted
}

///|
pub fn ClaimJudgment::text(self : ClaimJudgment) -> String {
  match self {
    Unknown => "unknown"
    Proven => "proven"
    Refuted => "refuted"
  }
}

///|
pub fn ClaimJudgment::parse(text : String) -> ClaimJudgment? {
  match text {
    "unknown" => Some(Unknown)
    "proven" => Some(Proven)
    "refuted" => Some(Refuted)
    _ => None
  }
}

///|
/// What to do about a claim. Independent of its judgment.
#derive(Eq, Debug)
pub(all) enum Disposition {
  Unresolved
  Actionable
  NoChange
  NeedsBenchmark
  NeedsContract
}

///|
pub fn Disposition::text(self : Disposition) -> String {
  match self {
    Unresolved => "unresolved"
    Actionable => "actionable"
    NoChange => "no_change"
    NeedsBenchmark => "needs_benchmark"
    NeedsContract => "needs_contract"
  }
}

///|
pub fn Disposition::parse(text : String) -> Disposition? {
  match text {
    "unresolved" => Some(Unresolved)
    "actionable" => Some(Actionable)
    "no_change" => Some(NoChange)
    "needs_benchmark" => Some(NeedsBenchmark)
    "needs_contract" => Some(NeedsContract)
    _ => None
  }
}

///|
/// What kind of engineering question a claim asks.
#derive(Eq, Debug)
pub(all) enum ClaimKind {
  Correctness
  Duplication
  ApiGap
  Performance
  Documentation
  Consistency
}

///|
pub fn ClaimKind::text(self : ClaimKind) -> String {
  match self {
    Correctness => "correctness"
    Duplication => "duplication"
    ApiGap => "api_gap"
    Performance => "performance"
    Documentation => "documentation"
    Consistency => "consistency"
  }
}

///|
pub fn ClaimKind::parse(text : String) -> ClaimKind? {
  match text {
    "correctness" => Some(Correctness)
    "duplication" => Some(Duplication)
    "api_gap" => Some(ApiGap)
    "performance" => Some(Performance)
    "documentation" => Some(Documentation)
    "consistency" => Some(Consistency)
    _ => None
  }
}

///|
/// How a piece of evidence was produced. Only `analyzer_fact` can cite the
/// analyzer's own evidence ids; every other method stays agent-submitted
/// provenance.
#derive(Eq, Debug)
pub(all) enum EvidenceMethod {
  SourceRead
  Contract
  CompileCheck
  DifferentialTest
  Benchmark
  AnalyzerFact
  Proof
}

///|
pub fn EvidenceMethod::text(self : EvidenceMethod) -> String {
  match self {
    SourceRead => "source_read"
    Contract => "contract"
    CompileCheck => "compile_check"
    DifferentialTest => "differential_test"
    Benchmark => "benchmark"
    AnalyzerFact => "analyzer_fact"
    Proof => "proof"
  }
}

///|
pub fn EvidenceMethod::parse(text : String) -> EvidenceMethod? {
  match text {
    "source_read" => Some(SourceRead)
    "contract" => Some(Contract)
    "compile_check" => Some(CompileCheck)
    "differential_test" => Some(DifferentialTest)
    "benchmark" => Some(Benchmark)
    "analyzer_fact" => Some(AnalyzerFact)
    "proof" => Some(Proof)
    _ => None
  }
}

///|
/// The ledger's own identity: it names one dataset, exactly.
pub struct LedgerMeta {
  schema : String
  dataset_id : String
  source_snapshot_id : String
  analysis_key : String
}

///|
pub fn LedgerMeta::new(
  schema~ : String,
  dataset_id~ : String,
  source_snapshot_id~ : String,
  analysis_key~ : String,
) -> LedgerMeta {
  { schema, dataset_id, source_snapshot_id, analysis_key, }
}

///|
/// A source location a claim talks about.
pub struct LedgerLocation {
  file : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}

///|
/// A documented contract a claim relies on.
pub struct ContractRef {
  file : String
  line : Int32
  description : String
}

///|
/// A submitted claim: one atomic falsifiable sentence with its locations.
pub struct Claim {
  claim_id : String
  candidate_ids : Array[String]
  root_cause_key : String
  kind : ClaimKind
  proposition : String
  locations : Array[LedgerLocation]
  assumptions : Array[String]
  target_restrictions : Array[String]
  contract_refs : Array[ContractRef]
  would_change_my_mind : String
  proposed_remedy : String?
}

///|
/// One submitted artifact: an exact relative path under `artifacts/` and its
/// digest.
pub struct SubmittedArtifact {
  path : String
  sha256 : String
}

///|
/// What a piece of submitted evidence does to its claim: support it,
/// contradict it, or leave it undecided. A method label is not a relation.
#derive(Eq, Debug)
pub(all) enum EvidenceRelation {
  Supports
  Contradicts
  Inconclusive
}

///|
pub fn EvidenceRelation::text(self : EvidenceRelation) -> String {
  match self {
    Supports => "supports"
    Contradicts => "contradicts"
    Inconclusive => "inconclusive"
  }
}

///|
pub fn EvidenceRelation::parse(text : String) -> EvidenceRelation? {
  match text {
    "supports" => Some(Supports)
    "contradicts" => Some(Contradicts)
    "inconclusive" => Some(Inconclusive)
    _ => None
  }
}

///|
/// A structured witness: the input, what was expected, what was observed, the
/// target it ran on and the assumptions it rests on.
pub struct Counterexample {
  input : Json
  expected : Json
  observed : Json
  target : String
  assumptions : Array[String]
}

///|
/// A submitted piece of evidence for a claim.
pub struct LedgerEvidence {
  claim_id : String
  evidence_id : String
  evidence_method : EvidenceMethod
  relation : EvidenceRelation
  statement : String
  artifacts : Array[SubmittedArtifact]
  analyzer_evidence_ids : Array[String]
  source_refs : Array[LedgerLocation]
  limitations : Array[String]
  counterexample : Counterexample?
}

///|
/// A reviewed decision. Decisions are never edited or deleted: the latest one
/// by sequence is effective, and earlier ones stay in the history.
pub struct LedgerDecision {
  claim_id : String
  judgment : ClaimJudgment
  disposition : Disposition
  evidence_ids : Array[String]
  reason : String
  reviewer : String
}

///|
/// An investigation annotation for one candidate.
pub struct Annotation {
  candidate : String
  state : InvestigationState
  note : String
}

///|
pub fn Annotation::new(
  candidate~ : String,
  state~ : InvestigationState,
  note~ : String,
) -> Annotation {
  { candidate, state, note, }
}

///|
/// One appended event.
pub struct LedgerEvent {
  schema : String
  seq : Int32
  prev : String?
  event_id : String
  dataset_id : String
  kind : String
  payload : Json
}

///|
/// The replayed ledger: what the events say, in order.
pub struct LedgerState {
  meta : LedgerMeta
  events : Array[LedgerEvent]
  annotations : Map[String, Annotation]
  /// Every annotation event in sequence, so a validator checks each one, not
  /// only the latest per candidate.
  annotation_history : Array[Annotation]
  claims : Map[String, Claim]
  claim_order : Array[String]
  evidence : Map[String, LedgerEvidence]
  evidence_order : Array[String]
  decisions : Map[String, Array[LedgerDecision]]
  /// claim id -> the sequence of its latest decision
  decision_seq : Map[String, Int32]
}

///|
/// The head event id, `None` for an empty ledger.
pub fn LedgerState::head(self : LedgerState) -> String? {
  match self.events.get(self.events.length() - 1) {
    Some(event) => Some(event.event_id)
    None => None
  }
}

///|
/// The next sequence number.
pub fn LedgerState::next_seq(self : LedgerState) -> Int32 {
  self.events.length() + 1
}

///|
/// The latest decision for a claim, if any.
pub fn LedgerState::latest_decision(
  self : LedgerState,
  claim_id : String,
) -> LedgerDecision? {
  match self.decisions.get(claim_id) {
    Some(list) => list.get(list.length() - 1)
    None => None
  }
}

///|
/// The investigation state of a candidate: `unexamined` without an event.
pub fn LedgerState::state_of(
  self : LedgerState,
  candidate : String,
) -> InvestigationState {
  match self.annotations.get(candidate) {
    Some(annotation) => annotation.state
    None => Unexamined
  }
}

///|
/// The annotation of a candidate, note included.
pub fn LedgerState::annotation_of(
  self : LedgerState,
  candidate : String,
) -> Annotation? {
  self.annotations.get(candidate)
}

///|
/// Every claim that names this candidate.
pub fn LedgerState::claims_for(
  self : LedgerState,
  candidate : String,
) -> Array[Claim] {
  let out : Array[Claim] = []
  for claim_id in self.claim_order {
    match self.claims.get(claim_id) {
      Some(claim) =>
        if claim.candidate_ids.contains(candidate) {
          out.push(claim)
        }
      None => ()
    }
  }
  out
}
