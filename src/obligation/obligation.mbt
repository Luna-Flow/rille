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
/// A named rewrite. Each kind names the structural rules that can produce it
/// and one static obligation table: the propositions a proof of that rewrite
/// would have to establish.
pub(all) enum RewriteKind {
  /// Evaluate one shared occurrence of a condition that repeats textually.
  MergeRepeatedCondition
  /// Replace two branches that have the same shape with one.
  MergeSimilarBranches
  /// Replace two loops that have the same shape with one.
  MergeSimilarLoops
}

///|
pub fn RewriteKind::name(self : RewriteKind) -> String {
  match self {
    MergeRepeatedCondition => "merge_repeated_condition"
    MergeSimilarBranches => "merge_similar_branches"
    MergeSimilarLoops => "merge_similar_loops"
  }
}

///|
/// The one-line intent of the rewrite, phrased as what the change does to the
/// code rather than as what it is supposed to preserve.
pub fn RewriteKind::intent(self : RewriteKind) -> String {
  match self {
    MergeRepeatedCondition =>
      "evaluate one shared occurrence of a condition that repeats textually"
    MergeSimilarBranches => "replace two branches of the same shape with one"
    MergeSimilarLoops => "replace two loops of the same shape with one"
  }
}

///|
pub fn RewriteKind::parse(text : String) -> RewriteKind? {
  match text {
    "merge_repeated_condition" => Some(MergeRepeatedCondition)
    "merge_similar_branches" => Some(MergeSimilarBranches)
    "merge_similar_loops" => Some(MergeSimilarLoops)
    _ => None
  }
}

///|
/// Every kind, in the order a reader should try them.
pub fn rewrite_kinds() -> Array[RewriteKind] {
  [MergeRepeatedCondition, MergeSimilarBranches, MergeSimilarLoops]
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
    MergeRepeatedCondition => ["structural/repeated_condition_text"]
    MergeSimilarBranches => ["structural/similar_branch_shape"]
    MergeSimilarLoops => ["structural/similar_loop_shape"]
  }
}

///|
/// The kinds that apply to one rule, possibly none: `simple_branch_shape`
/// metrics such as deep nesting and decision density produce no rewrite.
pub fn RewriteKind::for_rule(rule : String) -> Array[RewriteKind] {
  rewrite_kinds().filter(kind => kind.rules().contains(rule))
}

///|
/// One obligation of a plan: the proposition that has to be established, and
/// why the rewrite needs it.
pub struct Obligation {
  proposition : String
  requires : String
}

///|
pub fn Obligation::proposition(self : Obligation) -> String {
  self.proposition
}

///|
pub fn Obligation::requires(self : Obligation) -> String {
  self.requires
}

///|
/// The static table of a kind, cheapest and most local first, the semantic
/// proof last.
///
/// The propositions are the ones the analyzer already computes for these
/// rules (`src/evidence`), so an obligation is never a proposition no record
/// can state. A table is fixed: it does not grow or shrink with a dataset.
pub fn RewriteKind::obligations(self : RewriteKind) -> Array[Obligation] {
  let rows : Array[(String, String)] = match self {
    MergeRepeatedCondition =>
      [
        (
          "same_condition_text", "the repeated occurrences must be the same boolean expression, not merely the same text",
        ),
        (
          "same_lexical_bindings", "every name in the condition must resolve to the same binding: shadowing makes equal text unequal",
        ),
        (
          "same_reaching_definition", "each referenced binding must reach the same definition at both occurrences",
        ),
        (
          "value_stability", "no assignment, loop join or unknown call may change a referenced value between the occurrences",
        ),
        (
          "same_runtime_value", "the condition must compute the same value at both sites, which is what the merged site would compute",
        ),
        (
          "predicate_equivalence", "the merged condition must accept exactly the inputs either occurrence accepted, in one finite boolean model",
        ),
      ]
    MergeSimilarBranches =>
      [
        (
          "region_compatibility", "both branches must sit in the same execution-region kind, so the surviving code runs as often as either did",
        ),
        (
          "same_effect_kinds", "the two branch regions must have the same effect kinds: a moved call or mutation changes what runs",
        ),
        (
          "behavior_equivalence", "equal shape and equal effect kinds must not be mistaken for equal behaviour, and this obligation is the behaviour itself",
        ),
      ]
    MergeSimilarLoops =>
      [
        (
          "region_compatibility", "both loop bodies must sit in the same execution-region kind, so merging does not change how often the body runs",
        ),
        (
          "same_effect_kinds", "the two loop bodies must have the same effect kinds: a moved call or mutation changes what runs",
        ),
        (
          "behavior_equivalence", "equal shape and equal effect kinds must not be mistaken for equal behaviour, and this obligation is the behaviour itself",
        ),
      ]
  }
  rows.map(row => { proposition: row.0, requires: row.1, })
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
    BudgetTooSmall(message~) =>
      logger.write_string("budget too small: \{message}")
  }
}

///|
fn field(json : Json, key : String) -> Json? {
  match json {
    Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn string_field(json : Json, key : String) -> String? {
  match field(json, key) {
    Some(Json::String(text)) => Some(text)
    _ => None
  }
}

///|
fn require(candidate : Json, key : String) -> String raise ObligationError {
  match string_field(candidate, key) {
    Some(text) => text
    None =>
      raise MalformedCandidate(
        message="the candidate record has no string `\{key}`",
      )
  }
}

///|
/// The status of one proposition: a refutation outranks a proof, and records
/// that disagree never add up to a proof.
fn status_of(
  proposition : String,
  records : Array[@dataset.CandidateEvidence],
) -> ObligationStatus {
  let mut stated = false
  let mut proven = false
  let mut unknown = false
  for record in records {
    if record.proposition() != proposition {
      continue
    }
    stated = true
    match record.judgment() {
      "refuted" => return Refuted
      "proven" => proven = true
      _ => unknown = true
    }
  }
  if !stated {
    Missing
  } else if proven && !unknown {
    Proven
  } else {
    Unknown
  }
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
  record : @dataset.CandidateEvidence,
) -> Int32? {
  match record.model_id() {
    None => None
    Some(id) =>
      match index_in(models, id) {
        Some(index) => Some(index)
        None => {
          models.push(id)
          Some(models.length() - 1)
        }
      }
  }
}

///|
fn evidence_json(
  record : @dataset.CandidateEvidence,
  models : Array[String],
) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string(record.id())
  m["judgment"] = Json::string(record.judgment())
  m["necessary"] = Json::boolean(record.necessary())
  m["verification_method"] = Json::string(record.verification_method())
  m["detail"] = Json::string(record.detail())
  m["model"] = match model_index(models, record) {
    Some(index) => Json::number(index.to_double())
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
/// The candidate's rule must be one the kind applies to. Every obligation is
/// evaluated against records that state the same proposition and nothing else,
/// so an obligation is `missing` unless the dataset asked the very question the
/// rewrite depends on.
pub fn plan(
  kind~ : RewriteKind,
  candidate~ : Json,
  records~ : Array[@dataset.CandidateEvidence],
  dataset~ : String,
  semantic_version~ : String = "",
) -> Json raise ObligationError {
  let id = require(candidate, "id")
  let rule = require(candidate, "rule")
  let summary = match string_field(candidate, "summary") {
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
  // semantic-local/2 decided predicate equivalence on the paths that reach the
  // sites. That was never a global proof, so a record produced by that model
  // can never discharge the global proposition, whatever its judgment says.
  let legacy_predicate = semantic_version == "semantic-local/2"
  let models : Array[String] = []
  let rows : Array[(ObligationStatus, Json)] = []
  for obligation in planned {
    let matching = records_of(obligation.proposition(), records)
    let mut status = status_of(obligation.proposition(), records)
    let mut note = ""
    if legacy_predicate && obligation.proposition() == "predicate_equivalence" {
      status = Unknown
      note = "legacy_path_qualified_semantics: semantic-local/2 decided predicate equivalence on the sites' paths, so its record is not a global equivalence proof"
    }
    let m : Map[String, Json] = Map([])
    m["obligation"] = Json::string(kind.name() + "." + obligation.proposition())
    m["proposition"] = Json::string(obligation.proposition())
    m["requires"] = Json::string(obligation.requires())
    m["status"] = Json::string(status.text())
    if note != "" {
      m["note"] = Json::string(note)
    }
    m["evidence"] = Json::array(
      matching.map(record => evidence_json(record, models)),
    )
    rows.push((status, Json::object(m)))
  }
  let proven = count_of(rows, Proven)
  let refuted = count_of(rows, Refuted)
  let unknown = count_of(rows, Unknown)
  let missing = count_of(rows, Missing)
  let status : PlanStatus = if refuted > 0 {
    Blocked
  } else if unknown > 0 || missing > 0 {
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
  let mut first_open : Obligation? = None
  for obligation in planned {
    if first_open is None {
      let open_status = status_of(obligation.proposition(), records)
      if open_status is Missing || open_status is Unknown {
        first_open = Some(obligation)
      }
    }
  }
  let next_action = match status {
    Blocked =>
      "a refuted obligation blocks \{kind.name()} on this candidate: do not propose the rewrite; record what changed, or choose another candidate"
    Incomplete =>
      match first_open {
        Some(obligation) =>
          "record evidence that establishes \{obligation.proposition()}: \{obligation.requires()}"
        None =>
          "record evidence for every obligation before proposing the rewrite"
      }
    ObligationsMet =>
      "every obligation has a proven record; that still does not certify the rewrite: perform it and check the result with a named verifier"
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
  rewrite_json["intent"] = Json::string(kind.intent())
  rewrite_json["rules"] = Json::array(kind.rules().map(Json::string))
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
  m["obligations"] = Json::array(rows.map(row => row.1))
  // Model ids are referenced by index from each evidence row: one id is long
  // and usually shared, so writing it once keeps the document bounded.
  m["models"] = Json::array(models.map(Json::string))
  m["counts"] = Json::object(obligation_count)
  m["status"] = Json::string(status.text())
  m["necessary_not_planned"] = Json::object(unplanned_json)
  m["transformation_correctness"] = Json::object(correctness)
  m["certifies_transformation"] = Json::boolean(false)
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
