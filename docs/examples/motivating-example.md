# Why a repeated condition is not a rewrite

A language model can see that two conditions are spelled the same. It cannot,
from the text alone, tell whether removing one is safe. This example shows the
gap and what a bounded analyzer can put on each side of it.

Run it yourself: `cd docs/examples/motivating && moon test`. The analyzer output
quoted below is from the published v0.0.4 and is archived in
[`motivating/verification.md`](motivating/verification.md).

## Three functions

```moonbit
pub fn repeated(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut n = 0
  if alpha_flag && beta_flag { n += 1 }
  if alpha_flag && beta_flag { n += 2 }
  n
}

pub fn state_changes(alpha_flag : Bool, beta_flag : Bool) -> Int {
  let mut enabled = alpha_flag
  let mut n = 0
  if enabled && alpha_flag { n += 1 }
  enabled = beta_flag
  if enabled && alpha_flag { n += 2 }
  n
}

pub fn repeated_rewrite(alpha_flag : Bool, beta_flag : Bool) -> Int {
  if alpha_flag && beta_flag { 3 } else { 0 }
}
```

`repeated_rewrite` is correct for `repeated`. For `state_changes` it is wrong:
with `alpha_flag = true, beta_flag = false` the original returns 1 and the
rewrite returns 0, because `enabled` is reassigned between the two tests.

## What rille 0.0.4 reports

```bash
rille scan --module /abs/docs/examples/motivating --target native \
  --profile evidence --out /abs/analysis/motivating
rille findings --db /abs/analysis/motivating --limit 10 --max-output-bytes 16384
```

Two candidates:

- `cand-922f1dd1…` — condition `` `alpha_flag && beta_flag` `` repeats in `repeated`;
- `cand-9a45ec49…` — condition `` `enabled && alpha_flag` `` repeats in `state_changes`.

Then `rille inspect --id <candidate> --view evidence` reports atomic
propositions. For the first candidate: `same_condition_text`,
`same_lexical_bindings`, `same_reaching_definition`, `value_stability`,
`same_region_kind` and `predicate_equivalence` are **proven**;
`same_runtime_value` and `region_compatibility` are **unknown**. For the second:
`same_reaching_definition` is **refuted**, `predicate_equivalence` is
**unknown**, and `unsupported_semantics` is **unknown**.

Both candidates still carry `obligation_status: unknown`, because a necessary
obligation is not proven and no transformation was named. That is the intended
behavior: the analyzer narrows the question; it does not answer it.

## The independent oracle

The module's tests enumerate the four `Bool` inputs with literal expected
values:

- `repeated` equals `repeated_rewrite` on all four inputs;
- `state_changes` returns 1, 0, 3, 0 for `(true,false)`, `(false,true)`,
  `(true,true)`, `(false,false)`, so the same rewrite disagrees on the first.

`moon test` prints `Total tests: 2, passed: 2, failed: 0.` This is an exact
oracle for these total finite `Bool` functions on the tested target. It is not a
proof about other inputs, other types or another backend.

## What is automated, and what is not

| Automated | Requires review |
| --- | --- |
| inventory, candidate identity, first site | whether the repeated text is the same problem |
| atomic propositions and their judgments | whether the claim's assumptions are acceptable |
| bounded local graph of the decisions | whether the rewrite is correct as a whole |
| — | whether the change is faster or smaller |

No structural candidate, and no proven atomic proposition, is a proof of a
rewrite. "The obligations hold" is not "the rewrite is correct". A performance
claim needs a paired measurement; the structural count is not one.

## The small print

- The finite model covers two `Bool` parameters and the supported connectives.
  Anything else is reported as `unsupported_semantics: unknown`, not assumed.
- `unknown` is an answer, not a failure: it says what was not established.
- Candidate ids are bound to the source snapshot; a changed source invalidates
  them.
- The raw analyzer responses, exact commands and toolchain are in
  [`motivating/verification.md`](motivating/verification.md).
