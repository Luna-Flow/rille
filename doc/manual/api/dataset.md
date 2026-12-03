# `dataset`: API

- `Dataset::build(ScanResult)` — the `rille.analysis/2` model.
- `Dataset::files()` — every relative path and text; writing is the
  executable's job.
- `Dataset::manifest_json`, `document` — manifest and in-memory document.
- `Candidate::to_json`, `EvidenceRecord::to_json`, `EntryRecord::to_json`.
- `Dataset::attach_evidence`, `set_correctness`, `set_benefit`,
  `refresh_statistics` — evidence attachment without rewriting structural
  findings.
- `DatasetView::new` and `DatasetView::findings` / `inspect` — bounded,
  deterministic queries over parsed artifacts.
- `FindingFilter::new`; `DatasetError::StaleCursor | InvalidCursor |
  NotFound | InvalidJson | InvalidManifest`.
- `SourceSnapshot`, `EntryRef`, `SiteRef`, `OccurrenceRef`, `RuleConfig`,
  `CandidateId`, `EvidenceId`, `Judgment`, `ModelRef`, `Benefit`.

See [design](../design/dataset.md).
