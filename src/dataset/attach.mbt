// Attaching evidence and judgments to an already-built dataset. Structural
// candidates are immutable observations; semantic claims and rewrite
// obligations are attached separately and never rewrite the finding.

///|
pub fn Dataset::candidate_index(self : Dataset, id : CandidateId) -> Int32? {
  for i in 0..<self.candidates.length() {
    if self.candidates[i].id == id {
      return Some(i)
    }
  }
  None
}

///|
/// Appends evidence records to one candidate. Records are never merged by
/// source site alone: their identity includes the proposition.
pub fn Dataset::attach_evidence(
  self : Dataset,
  id : CandidateId,
  records : Array[EvidenceRecord],
) -> Unit {
  match self.candidate_index(id) {
    Some(i) => {
      let candidate = self.candidates[i]
      for record in records {
        if !candidate.evidence_records.iter().any(r => r.id == record.id) {
          candidate.evidence_records.push(record)
        }
      }
    }
    None => ()
  }
}

///|
pub fn Dataset::set_correctness(
  self : Dataset,
  id : CandidateId,
  judgment : Judgment,
) -> Unit {
  match self.candidate_index(id) {
    Some(i) => self.candidates[i].correctness = judgment
    None => ()
  }
}

///|
pub fn Dataset::set_benefit(
  self : Dataset,
  id : CandidateId,
  benefit : Benefit,
) -> Unit {
  match self.candidate_index(id) {
    Some(i) => self.candidates[i].benefit = benefit
    None => ()
  }
}

///|
/// Recomputes the statistics after evidence attachment. Counters stay
/// derived; no caller updates them by hand.
pub fn Dataset::refresh_statistics(self : Dataset) -> Unit {
  self.statistics = statistics_of(
    self.entries,
    self.candidates,
    self.raw_candidates,
  )
}
