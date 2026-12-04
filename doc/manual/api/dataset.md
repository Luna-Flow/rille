# `dataset`: API

- `Dataset::build(ScanResult)` — the `rille.analysis/2` model.
- `Dataset::files()` — every relative path and text; writing is the
  executable's job.
- `Dataset::manifest_json`, `document` — manifest and in-memory document.
- `Candidate::to_json`, `EvidenceRecord::to_json`, `EntryRecord::to_json`.
- `Dataset::attach_evidence`, `set_correctness`, `set_benefit`,
  `set_transformation`, `refresh_statistics` — evidence attachment without
  rewriting structural findings.
- `DatasetView::new` and the bounded, deterministic queries over parsed
  artifacts: `findings`, `inspect`, and in the unreleased v0.0.5 working tree
  `findings_compact`, `finding_groups`, `inspect_batch`, `coverage_page` and
  `coverage_groups`. `QueryIo` counts the artifact reads a query makes.
- `DatasetView::evidence_set` (v0.0.5 working tree) — the one validated reader
  of a candidate's evidence: an `EvidenceSet` of `CandidateEvidence` records
  bound to the dataset, snapshot, target and semantic model version.
- `interpret_evidence`, `EvidenceSet::interpret` (v0.0.5 working tree) — the
  shared semantic admission every consumer asks: an `EvidenceInterpretation`
  with the raw and the effective judgment, an `EvidenceAdmission`
  (`CurrentSemantic`, `Historical`, `Structural`, `Undecided`, `Rejected`) and
  a stable reason code. `valid_witness` checks that a refutation's witness is a
  complete valuation of its model's domain.
- `FindingFilter::new`; `DatasetError::InvalidJson | InvalidManifest |
  NotFound | InvalidCursor | StaleCursor | BudgetTooSmall`.
- `SourceSnapshot`, `EntryRef`, `SiteRef`, `OccurrenceRef`, `RuleConfig`,
  `CandidateId`, `EvidenceId`, `Judgment`, `ModelRef`, `Benefit`,
  `EvidenceSubject`, `SubjectScope`, `PathSubject`.

The generated interface `src/dataset/pkg.generated.mbti` is the complete list.
See [design](../design/dataset.md).
