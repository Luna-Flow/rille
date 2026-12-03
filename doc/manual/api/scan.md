# `scan`: API

- `scan(repository, selection, profile~, findings~, depth~, producer~)` —
  one resolver per immutable workspace and target, one inventory, one
  `ScanResult`.
- `Profile::Structural | Evidence`; `FindingScope::Selected | Reachable`.
- `ScanResult::inventory`, `scope`, `entries`, `findings`, `coverage`,
  `accounting`, `raw_findings`, `to_json`.
- `ScannedEntry::id`, `declaration`, `status`, `reasons`, `graph`,
  `findings` — complete, partial or failed coverage per entry.
- `ScanFinding`, `ScanOccurrence` — deduplicated cross-entry structural
  findings with every occurrence.
- `EntryId` — structured package/name/depth identity.

`scan` never turns a successful graph construction into a claim of complete
semantic coverage; the profile and coverage records say what was established.
