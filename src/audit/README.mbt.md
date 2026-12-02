# audit

Rules over a decision graph: an ordered `RuleSet` of deterministic checks,
each returning a `RuleReport` (complete, partial or skipped) with `Finding`s
and diagnostics. A finding is a structural observation — its anchors, the
sites they belong to, a summary and evidence — never a proof of equivalence
or a rewrite verdict.

```moonbit nocheck
let subject = Subject::new(graph, producer)
let rule = Rule::new(id="if_nodes", version="1", check=subject => { ... })
let run = RuleSet::singleton(rule).run(subject)
for execution in run.reports() {
  let report = execution.report()
  for finding in report.findings() {
    for site in finding.sites() { ... }
  }
}
```

`RuleSet` is a monoid under `combine` (ordered concatenation): `empty` is the
unit, `combine` is associative, and duplicate rules run once per occurrence
in order. Every execution carries its authoritative id, version, ordinal and
report; the runner never invents them from user text.

See `doc/manual/api/audit.md`, `tutorial/audit.md` and `design/audit.md`.
