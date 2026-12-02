# flow design

## Goal

Semantic helpers over a decision graph. The first piece is the
possible-effects summary algebra: a conservative set of effect kinds per
piece of code, with a sound join.

## The effect algebra (DESIGN §5)

- A summary is a subset of eight kinds (`ReadState`, `WriteState`,
  `Allocate`, `Raise`, `Abort`, `Suspend`, `External`, `Diverge`), held in a
  private bitset.
- `empty` is the empty set; `unknown` (all kinds) is the most conservative
  summary; `join` is set union. Union is commutative, associative and
  idempotent, with `empty` as unit and `unknown` as absorbing element.
- `may_have` is membership; `subset_of` is the subset order. An unknown cause
  is a separate diagnostic, never part of the summary's equality, and a
  summary equality says nothing about program order (two writes have the same
  summary as one but are not interchangeable).

## Boundaries

- The algebra says nothing about how a summary is computed from a program;
  that analysis arrives with the semantic projection.
- "No known effect" is not a proof of purity or termination; `unknown` is the
  default for anything unmodeled.
