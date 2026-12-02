# audit/structural

Experimental structural rules: the structural forms of the historical
detectors D1, D4, D17, D6 and D15. Every finding is a structural hypothesis
— an observation to read — never a proof of a defect or a rewrite. Each rule
scopes to a function's own sites, so an expanded callee's decisions are not
counted as the caller's complexity.

```moonbit nocheck
///|
let rules = RuleSet::singleton(repeated_condition_text(min_length=8))
  .combine(RuleSet::singleton(deep_nesting(min_depth=2)))
  .combine(RuleSet::singleton(decision_density(min_decisions=10)))
  .combine(RuleSet::singleton(similar_branch_shape()))
  .combine(RuleSet::singleton(similar_loop_shape()))

///|
let run = rules.run(subject)
```

Thresholds are validated at construction: a non-positive threshold raises
`RuleArgError`. Rule versions record the normalization (white space is
collapsed) and the threshold. Old detector IDs are migration aliases, not
stable semantic identity.

See `doc/manual/api/audit.md` and `design/audit.md`.
