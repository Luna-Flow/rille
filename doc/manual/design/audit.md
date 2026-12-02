# audit design

## Goal

Rules over a subject: an ordered sequence of deterministic checks, each
returning a report (complete, partial or skipped) with findings and
diagnostics. A finding is a structural observation — its anchors, the sites
they belong to, a summary and evidence — never a proof of a defect or a
rewrite.

## Decisions

- `RuleSet` is the free monoid over rules: `combine` is ordered
  concatenation, `empty` is the unit, and duplicates are preserved. The
  runner assigns each execution its authoritative id, version and ordinal,
  never from user text. A check is a pure deterministic function by contract;
  the type does not enforce purity.
- `Finding::new` validates anchors (non-empty, all nodes of the subject's
  graph) and derives sites from the owning graph; it rejects empty or foreign
  anchors with `FindingError`. Findings carry occurrence anchors; site
  grouping is derived, not fabricated.
- The `rille.audit/1` document is separate from `rille.graph/1` and keeps a
  fixed field order, so equal batches print equal text. A commit that is
  unknown or dirty is preserved as unknown with its reason, never guessed.
- Structural rules scope to a function's own sites: an expanded callee's
  decisions are not the caller's complexity. D1 compares exact normalized
  text (not binding equality); D4/D17 are metrics; D6/D15 compare projected
  shapes, not full bodies.

## Boundaries

- No proof, coverage or correctness claims from structural hits; a finding is
  a hypothesis.
- Module-wide pair rules (D5/D16) need a corpus snapshot, not one subject;
  they stay out of the per-graph interface.
