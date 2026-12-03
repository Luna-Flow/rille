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

A direct source read or a written contract can come first: the ladder is about
cost and adequacy, not about doing an analyzer query before reading code.

## The checked-in fixture

`skill/examples/verification/` is a runnable module. The implementation under
test is a map lookup; the oracle is a linear scan over the same pairs that never
calls `Map`, so it cannot inherit a map bug:

```moonbit
pub fn lookup(table : Map[Int, Int], key : Int) -> Int? {
  table.get(key)
}

pub fn linear(keys : Array[Int], values : Array[Int], key : Int) -> Int? {
  let mut i = 0
  while i < keys.length() {
    if keys[i] == key {
      return Some(values[i])
    }
    i += 1
  }
  None
}
```

The test inserts `key = i * 3`, `value = i * 7 + 1` for `i` in `0..<32`, then
checks every inserted key (including key `0` in slot 0), a missing key, a
negative key, and 100 deterministic pseudo-random keys from a fixed-seed
`UInt32` LCG. Every expectation comes from `linear`, not from `lookup`. A
negative control asserts that a deliberately wrong expectation is false, so a
broken oracle cannot agree with everything.

Run it exactly as checked in:

```bash
cd skill/examples/verification
moon test
```

Actual output on the implementation toolchain:

```text
Total tests: 1, passed: 1, failed: 0.
```

## Three outcomes to record

| Outcome | Meaning |
| --- | --- |
| baseline passed | the oracle agrees with the current behavior on the tested inputs |
| counterexample found | the stated universal claim is refuted; keep the input, target and expected value |
| patched regression passed | the change fixes the counterexample and nothing the oracle pinned |

A passing baseline is not proof of all behavior: it covers the inputs and the
target that ran. A counterexample refutes the universal claim it contradicts,
and only that claim. A patched regression pass covers the tested inputs, not the
whole function.

## What a structural profile can and cannot say

Structural counts (occurrences, sites, branches) are observations about source
text. They are not throughput, allocation or latency, and a paired benchmark is
the only rung that measures those. Report the measured quantity, the target, the
toolchain and the workload; do not turn a structural count into a performance
claim.

## Aborts and filters

Use `assert_eq`/`fail` inside test bodies; `abort` ends the suite and hides the
rest. When abort behavior is the thing under test, test it once, alone, and
record the exit code. Check the installed toolchain's `moon test --help` before
using a filter flag; if there is no such flag, run the package's tests rather
than guessing one.

Reasoning examples that repeatedly go wrong, with their pinned sources:
`references/negative-examples.md`.
