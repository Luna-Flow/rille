# Motivating example: two repeated conditions, one rewrite

Three functions, all on two `Bool` parameters. One repeats a stable predicate;
one repeats the same condition *text* over a value that changes; one is the
rewrite that is correct for the first and wrong for the second.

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

## Run it

```bash
cd docs/examples/motivating
moon test
```

Actual output on the implementation toolchain:

```text
Total tests: 2, passed: 2, failed: 0.
```

The tests enumerate all four `Bool` inputs against literal expected values.
They prove the rewrite equals `repeated` on those inputs and that it changes
`state_changes` for `(true, false)`, so structural similarity alone does not
license it.

## Policies

`policy.readonly.example.json`, `policy.artifact.example.json` and
`policy.query.example.json` are the three policies the skill needs for this
module: read only, read the module and write an analysis directory, and read an
analysis directory. Replace the absolute paths.

## The analyzer view

`verification.md` records the exact released-0.0.4 commands, their output and
what each one does and does not establish, with the raw
`findings.json`, `evidence-*.json` and `graph-*.txt` files beside it.
