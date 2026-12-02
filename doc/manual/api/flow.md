# flow API

## Purpose

`flow` holds semantic helpers over a decision graph. The first piece is the
possible-effects summary algebra (DESIGN §5).

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/flow",
}
```

## Effects

```mbti
pub(all) enum EffectKind {
  ReadState
  WriteState
  Allocate
  Raise
  Abort
  Suspend
  External
  Diverge
}
pub fn EffectKind::name(Self) -> String
pub struct Effect
pub fn Effect::empty() -> Self
pub fn Effect::unknown() -> Self
pub fn Effect::singleton(EffectKind) -> Self
pub fn Effect::join(Self, Self) -> Self
pub fn Effect::may_have(Self, EffectKind) -> Bool
pub fn Effect::subset_of(Self, Self) -> Bool
pub fn Effect::kinds(Self) -> Array[EffectKind]
```

A summary is a set of kinds. `join` is set union — commutative, associative
and idempotent — with `empty` as the unit and `unknown` (all kinds) as the
absorbing element. These laws are tested by exhaustive enumeration over all
256 summaries. A summary equality says nothing about program order, and an
unknown cause is a separate diagnostic, never part of the summary's equality.

See [the design](../design/flow.md).
