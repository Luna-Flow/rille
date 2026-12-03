// Checking a replayed ledger against the dataset it names: the ledger may
// only talk about records and source locations that the dataset really has,
// and only about artifacts whose digest matches.

///|
/// What the dataset says, as the ledger sees it. The executable builds this
/// from the stored dataset; the ledger never reads the dataset itself.
///
/// The dataset stores source paths and digests, not the source text, so
/// `source_text` is empty unless the caller also reads the module. A bound is
/// checked only where it is known; a path is always checked.
pub struct ValidatorInputs {
  dataset_id : String
  source_snapshot_id : String
  analysis_key : String
  /// candidate id -> the analyzer evidence ids of that candidate
  candidate_evidence : Map[String, Array[String]]
  /// analyzer evidence id -> its candidate
  evidence_candidate : Map[String, String]
  /// module-relative source path -> unit, for every source input of the dataset
  source_paths : Map[String, Unit]
  /// module-relative source path -> its text, when the caller read the module
  /// and checked the bytes against the dataset's stored input digest
  source_text : Map[String, String]
  /// Whether every cited source file's text is in `source_text`, so line and
  /// column bounds were checked, not only the path and coordinate shape.
  source_bounds_verified : Bool
  /// ledger-relative artifact path -> its content
  artifacts : Map[String, String]
  /// analyzer evidence id -> its shared interpretation: the raw machine
  /// judgment, the effective judgment and whether it is admissible, from the
  /// validated reader and `@dataset.interpret_evidence`
  evidence_interpretation : Map[String, @dataset.EvidenceInterpretation]
}

///|
/// A `ValidatorInputs` with no source text: paths only.
pub fn ValidatorInputs::new(
  dataset_id~ : String,
  source_snapshot_id~ : String,
  analysis_key~ : String,
  candidate_evidence~ : Map[String, Array[String]],
  evidence_candidate~ : Map[String, String],
  source_paths~ : Map[String, Unit],
  artifacts~ : Map[String, String],
  evidence_interpretation~ : Map[String, @dataset.EvidenceInterpretation] = Map([],
  ),
) -> ValidatorInputs {
  {
    dataset_id,
    source_snapshot_id,
    analysis_key,
    candidate_evidence,
    evidence_candidate,
    source_paths,
    source_text: Map([]),
    source_bounds_verified: false,
    artifacts,
    evidence_interpretation,
  }
}

///|
/// The same inputs with the text of the cited source files. The caller must
/// have checked each text's bytes against the dataset's input digest; a file
/// the ledger cites but `texts` lacks leaves bounds unverified.
pub fn ValidatorInputs::with_source_text(
  self : ValidatorInputs,
  texts : Map[String, String],
  covers_every_cited_file~ : Bool,
) -> ValidatorInputs {
  {
    ..self,
    source_text: texts,
    source_bounds_verified: covers_every_cited_file,
  }
}

///|
pub fn ValidatorInputs::source_bounds_verified(self : ValidatorInputs) -> Bool {
  self.source_bounds_verified
}

///|
/// Every source path a ledger cites (claim locations, contract references and
/// evidence source references), sorted and unique.
pub fn cited_source_paths(state : LedgerState) -> Array[String] {
  let seen : Map[String, Unit] = Map([])
  for claim_id in state.claim_order {
    match state.claims.get(claim_id) {
      Some(claim) => {
        for location in claim.locations {
          seen[location.file] = ()
        }
        for reference in claim.contract_refs {
          seen[reference.file] = ()
        }
      }
      None => ()
    }
  }
  for evidence_id in state.evidence_order {
    match state.evidence.get(evidence_id) {
      Some(evidence) =>
        for location in evidence.source_refs {
          seen[location.file] = ()
        }
      None => ()
    }
  }
  let out : Array[String] = seen.keys().collect()
  out.sort()
  out
}

///|
fn line_count(text : String) -> Int32 {
  text.split("\n").count()
}

///|
/// The number of code points on a 1-based line, or `None` past the end.
fn line_width(text : String, line : Int32) -> Int32? {
  let mut index = 1
  for part in text.split("\n") {
    if index == line {
      let mut width = 0
      for _ in part {
        width += 1
      }
      return Some(width)
    }
    index += 1
  }
  None
}

///|
fn location_problem(
  location : LedgerLocation,
  inputs : ValidatorInputs,
) -> String? {
  if !inputs.source_paths.contains(location.file) {
    return Some("the location file \{location.file} is not a source input")
  }
  // `@source.Span`: lines and columns start at 1, columns count code points,
  // and the end is the position after the last character, so a zero-length
  // range on an empty line is `[l, 1]..[l, 1]`.
  let (start_line, start_col) = (location.start_line, location.start_col)
  let (end_line, end_col) = (location.end_line, location.end_col)
  if start_line < 1 || start_col < 1 || end_line < 1 || end_col < 1 {
    return Some(
      "the location of \{location.file} has a coordinate below 1 (lines and columns start at 1)",
    )
  }
  if start_line > end_line || (start_line == end_line && start_col > end_col) {
    return Some("the location of \{location.file} is reversed")
  }
  match inputs.source_text.get(location.file) {
    None => None
    Some(text) => {
      let lines = line_count(text)
      if end_line > lines {
        return Some(
          "the location of \{location.file} ends at line \{end_line}, the file has \{lines}",
        )
      }
      for
        pair in [(start_line, start_col, "starts"), (end_line, end_col, "ends")] {
        let (line, col, what) = pair
        match line_width(text, line) {
          Some(width) =>
            if col > width + 1 {
              return Some(
                "the location of \{location.file} \{what} at column \{col} of line \{line}, which has \{width} characters",
              )
            }
          None =>
            return Some(
              "the location of \{location.file} \{what} past the end of the file",
            )
        }
      }
      None
    }
  }
}

///|
/// Every problem found in the ledger against these inputs, in a stable order.
/// An empty array means the ledger's structure and references hold; it says
/// nothing about whether the claims are true.
pub fn validate_ledger(
  state : LedgerState,
  inputs : ValidatorInputs,
) -> Array[String] {
  let problems : Array[String] = []
  if state.meta.dataset_id != inputs.dataset_id {
    problems.push(
      "the ledger names dataset \{state.meta.dataset_id}, the dataset is \{inputs.dataset_id}",
    )
  }
  if state.meta.source_snapshot_id != inputs.source_snapshot_id {
    problems.push("the ledger names another source snapshot")
  }
  if state.meta.analysis_key != inputs.analysis_key {
    problems.push("the ledger names another analysis key")
  }
  for claim_id in state.claim_order {
    match state.claims.get(claim_id) {
      None => ()
      Some(claim) => {
        for candidate in claim.candidate_ids {
          if !inputs.candidate_evidence.contains(candidate) {
            problems.push(
              "the claim \{claim_id} names unknown candidate \{candidate}",
            )
          }
        }
        for location in claim.locations {
          match location_problem(location, inputs) {
            Some(problem) => problems.push("\{claim_id}: \{problem}")
            None => ()
          }
        }
        for reference in claim.contract_refs {
          if !inputs.source_paths.contains(reference.file) {
            problems.push(
              "the claim \{claim_id} cites a contract in \{reference.file}, which is not a source input",
            )
          } else if reference.line < 1 {
            // Checked whether or not the source text is known.
            problems.push(
              "the claim \{claim_id} cites line \{reference.line} of \{reference.file} (lines start at 1)",
            )
          } else {
            match inputs.source_text.get(reference.file) {
              Some(text) =>
                if reference.line > line_count(text) {
                  problems.push(
                    "the claim \{claim_id} cites line \{reference.line} of \{reference.file}, which has \{line_count(text)}",
                  )
                }
              None => ()
            }
          }
        }
      }
    }
  }
  for evidence_id in state.evidence_order {
    match state.evidence.get(evidence_id) {
      None => ()
      Some(evidence) => {
        for location in evidence.source_refs {
          match location_problem(location, inputs) {
            Some(problem) =>
              problems.push("the evidence \{evidence_id}: \{problem}")
            None => ()
          }
        }
        for artifact in evidence.artifacts {
          match inputs.artifacts.get(artifact.path) {
            None =>
              problems.push(
                "the evidence \{evidence_id} names a missing artifact \{artifact.path}",
              )
            Some(content) =>
              if digest(content) != artifact.sha256 {
                problems.push(
                  "the artifact \{artifact.path} does not match its SHA-256 digest",
                )
              }
          }
        }
        // An analyzer fact cites the admitted judgment exactly: it supports
        // only what current evidence proved and contradicts only what it
        // refuted. A historical, rejected or undecided record can be cited
        // only as inconclusive, so it never becomes decisive through a ledger
        // relation. Matching a judgment does not prove the claim's prose.
        if evidence.evidence_method is AnalyzerFact {
          for analyzer_id in evidence.analyzer_evidence_ids {
            match inputs.evidence_interpretation.get(analyzer_id) {
              Some(interpretation) => {
                let needed = match evidence.relation {
                  Supports => Some("proven")
                  Contradicts => Some("refuted")
                  Inconclusive => None
                }
                match needed {
                  None => ()
                  Some(_) if !interpretation.admissible() =>
                    problems.push(
                      "the evidence \{evidence_id} \{evidence.relation.text()} its claim by citing analyzer evidence \{analyzer_id}, which is not admissible (\{interpretation.admission().text()}: \{interpretation.reason()}); its machine judgment is \{interpretation.raw_judgment()} and its effective judgment \{interpretation.effective_judgment()}",
                    )
                  Some(judgment) if interpretation.effective_judgment() !=
                    judgment =>
                    problems.push(
                      "the evidence \{evidence_id} \{evidence.relation.text()} its claim by citing analyzer evidence \{analyzer_id}, whose machine judgment is \{interpretation.effective_judgment()}",
                    )
                  Some(_) => ()
                }
              }
              None => ()
            }
          }
        }
        for analyzer_id in evidence.analyzer_evidence_ids {
          match inputs.evidence_candidate.get(analyzer_id) {
            None =>
              problems.push(
                "the evidence \{evidence_id} cites unknown analyzer evidence \{analyzer_id}",
              )
            Some(candidate) => {
              let owned = match state.claims.get(evidence.claim_id) {
                Some(claim) => claim.candidate_ids.contains(candidate)
                None => false
              }
              if !owned {
                problems.push(
                  "the analyzer evidence \{analyzer_id} belongs to \{candidate}, not to the claim \{evidence.claim_id}",
                )
              }
            }
          }
        }
      }
    }
  }
  // Every annotation ever appended must name a candidate of this dataset, and
  // a deferral must say why: a later annotation of the same candidate does not
  // hide an invalid earlier one.
  for annotation in state.annotation_history {
    let candidate = annotation.candidate
    if !inputs.candidate_evidence.contains(candidate) {
      problems.push("an annotation names unknown candidate \{candidate}")
    }
    if annotation.state is Deferred && annotation.note.trim().is_empty() {
      problems.push("the deferred candidate \{candidate} has no reason")
    }
  }
  // Every historical decision is checked, not only the latest: a decision that
  // was invalid when it was appended cannot be hidden by a later valid one.
  for claim_id in state.claim_order {
    match state.decisions.get(claim_id) {
      Some(list) =>
        for decision in list {
          for evidence_id in decision.evidence_ids {
            match state.evidence.get(evidence_id) {
              Some(record) =>
                if record.claim_id != claim_id {
                  problems.push(
                    "a decision of \{claim_id} cites evidence \{evidence_id} of \{record.claim_id}",
                  )
                }
              None =>
                problems.push(
                  "a decision of \{claim_id} cites unknown evidence \{evidence_id}",
                )
            }
          }
          if decision.judgment is Refuted {
            let mut concrete = 0
            for evidence_id in decision.evidence_ids {
              match state.evidence.get(evidence_id) {
                Some(evidence) =>
                  match evidence.relation {
                    Contradicts =>
                      if evidence.counterexample is Some(_) ||
                        evidence.source_refs.length() > 0 {
                        concrete += 1
                      }
                    _ => ()
                  }
                None => ()
              }
            }
            if concrete == 0 {
              problems.push(
                "the refuted claim \{claim_id} has no concrete contradicting record",
              )
            }
          }
          if decision.judgment is Proven {
            let mut supports = 0
            for evidence_id in decision.evidence_ids {
              match state.evidence.get(evidence_id) {
                Some(evidence) =>
                  if evidence.relation is Supports {
                    supports += 1
                  }
                None => ()
              }
            }
            if supports == 0 {
              problems.push(
                "the proven claim \{claim_id} has no supporting record",
              )
            }
          }
        }
      None => ()
    }
  }
  problems
}
