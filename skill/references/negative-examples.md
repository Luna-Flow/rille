# Negative examples: observations that look stronger than they are

Each entry is a source observation, the proof boundary it does not cross, and
the remedy. None of these was produced by a rule the analyzer lacks; they are
reasoning traps around the evidence it already reports.

## 1. `capacity = 0` is not an argument against the growth path

- **Observation.** A buffer starts with `capacity = 0` and the code calls a
  function that doubles it.
- **Boundary.** Whether the doubling is correct is decided by the contract
  (`next_power_of_two(0) = 1`), not by the initial value. A doctest or the
  function's own guard settles it.
- **Remedy.** Read the growth function's contract, then state the case you
  covered.

## 2. An unstable sort does not promise stable ties

- **Observation.** Two equal keys come back in a different order than inserted.
- **Boundary.** The documented sort is unstable; equal keys have no promised
  order. A differing tie order is not a bug.
- **Remedy.** Cite the ordering contract before claiming a behavioral change.

## 3. A zero-based `offset(1)` in a one-character range is out of bounds

- **Observation.** `offset(1)` is called on a range of length 1.
- **Boundary.** The index is zero-based, so `offset(1)` is the second position,
  which does not exist for a length-1 view. A guard that looks redundant may be
  the only protection.
- **Remedy.** Check the index domain, not the spelling of the call.

## 4. Well-formed input hides the high/high/low witness

- **Observation.** On a well-formed worktree, a search returns the expected
  result and the audit probe passes.
- **Boundary.** The claim was about a malformed input: a high/high/low sequence
  with an unpaired leading surrogate. A well-formed input cannot refute or
  confirm it.
- **Remedy.** Construct the witness explicitly, or keep the claim `unknown`.

## 5. A `Map` grow path can keep slot 0 live

- **Observation.** A key inserted at slot 0 is still reachable after growth.
- **Boundary.** Slot 0 must stay live; a "cleanup" that clears it changes
  behavior. Equal-looking states before and after growth are not equal maps.
- **Remedy.** Treat the slot's liveness as part of the invariant.

## 6. Duplicate grow checks must not be hoisted before the existing-key check

- **Observation.** Two calls test the grow condition before updating.
- **Boundary.** An update of an existing key must not grow, even when
  `size >= grow_at`. Hoisting the check past the existing-key test changes
  behavior for that case.
- **Remedy.** Name the two cases separately; do not merge them by text.

## 7. The same region category is not the same path

- **Observation.** Two occurrences sit in regions of the same kind (`loop`,
  `branch`).
- **Boundary.** Equal categories do not imply equal execution paths. A witness
  from one region is not a witness for the other.
- **Remedy.** Compare the path facts, or leave the claim `unknown`.

## 8. A spelling difference is not a predicate difference

- **Observation.** `a && b` and `b && a` are spelled differently.
- **Boundary.** They are equal predicates in the finite Boolean model, and two
  different predicates may also be equivalent under a path constraint. Text
  equality decides neither.
- **Remedy.** Use the model and its assumptions, not the spelling.

## 9. TimSort's scratch bound needs a counterexample, not an intuition

- **Observation.** A merge needs scratch space proportional to the shorter run.
- **Boundary.** A buffer that assumes half the array is safe can fail for a
  specific run-length shape. The claim is refuted by a concrete input, not by
  the shape of the code.
- **Remedy.** State the input, the expected and the observed value.

## 10. Prove a redundant bound from the actual suffix contract

- **Observation.** In `moonbitlang/core` `builtin/string_methods.mbt`
  (pinned at `889712cf`), `StringView::replace_all` (line 2239) and
  `String::replace_all` (line 2289) find `old` in the current suffix `view`,
  then guard `end + old_len <= len` before copying (lines 2264 and 2314).
- **Boundary.** With a nonempty `old` and a successful find in the current
  suffix, the match index `end` satisfies `0 <= end` and
  `end + old_len <= view.length() <= len`, and the sum cannot overflow because
  the match fits a valid length. The guard is redundant by induction after
  suffix selection, but this is a source-level argument for that case, not a
  measured speedup and not a proof of the whole transformation.
- **Remedy.** The trap is to hoist or delete the guard because the text
  repeats; the valid route is the suffix contract. Remove the guard only with
  that induction written down (P20), a regression that detects a mutant
  changing the suffix advance, and the benefit recorded as unmeasured.
  `skill/examples/procedures/p20` runs this argument on a small model of the
  loop.

A related anti-rewrite: `Map::set_with_hash` in `builtin/linked_hash_map.mbt`
(line 185, same commit) updates an existing key without growing, so its grow
test must stay on the insert paths, after the existing-key check. No change to
Core is proposed here.

## What to record with a negative example

- the pinned source and lines;
- the observation the tool actually made;
- the proof boundary (model, assumptions, domain, target);
- the proposed remedy;
- what would refute the reasoning.
