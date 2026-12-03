# Verification: an independent oracle for each claim

A claim is worth submitting when something other than the implementation under
test can check it. Use the cheapest rung that is adequate:

| Rung | Oracle | Adequate for | Not adequate for |
| --- | --- | --- | --- |
| 1 | documented contract, doc comment, doctest | what the code promises | what it does when the contract is silent |
| 2 | existing tests in the repository | behavior someone already pinned | behavior nobody tested |
| 3 | source trace, count, or bounded proof | order, aliasing, reachability inside a small scope | throughput, allocation |
| 4 | compile probe, differential test against an independent reference | concrete input/output relations | timing |
| 5 | paired benchmark, same target and toolchain | measured benefit | correctness |

## A test that can fail

- State the precondition, the target and the exact versions.
- The expected result must come from the reference, never from the code under
  test.
- Include edge inputs, and a negative control that would fail if the oracle
  were wrong.
- Use `assert_eq`/`fail` inside test bodies; `abort` ends the suite and hides
  the rest. When abort behavior is the thing under test, test it once, alone,
  and record the exit code.
- Run the baseline on an isolated copy or worktree of the pinned tree. Never
  edit the tree you are measuring, and never test the toolchain's own
  `builtin` package by accident.

## MoonBit fixtures

```moonbit
///|
/// A fixed-seed LCG, so a failure is reproducible.
fn next(seed : UInt32) -> UInt32 {
  seed * 1664525U + 1013904223U
}

///|
test "linear lookup and the map agree" {
  let mut seed = 12345U
  let mut i = 0
  while i < 100 {
    seed = next(seed)
    let key = (seed % 97U).to_int()
    let mut expected = -1
    let mut j = 0
    while j < keys.length() {
      if keys[j] == key {
        expected = values[j]
        break
      }
      j += 1
    }
    assert_eq(lookup(key), expected)
    i += 1
  }
}
```

Check the installed toolchain's `moon test --help` before using a filter flag;
if there is no such flag, run the package's tests, not a guessed command.

## Three outcomes to record

| Outcome | Meaning |
| --- | --- |
| baseline passed | the oracle agrees with the current behavior |
| counterexample found | the claim is refuted; keep the input, target and expected value |
| patched regression passed | the change fixes the counterexample and nothing the oracle pinned |

A benchmark additionally needs the same target, toolchain, workload and warmup,
with repeated measurements; never publish an absolute timing promise from one
run. Report the memory cost when the change trades memory for time.
