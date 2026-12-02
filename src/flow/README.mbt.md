# flow

Semantic helpers over a decision graph. The first piece is the
possible-effects summary algebra (DESIGN §5): a summary is a set of
`EffectKind`s, `join` is set union, `empty` is the empty set and `unknown` is
the whole set.

```moonbit nocheck
let summary = Effect::singleton(WriteState).join(Effect::singleton(Raise))
summary.may_have(WriteState) // true
summary.subset_of(Effect::unknown()) // true
```

`join` is commutative, associative and idempotent; `empty` is its unit and
`unknown` its absorbing element. These are the mathematical laws, tested by
exhaustive enumeration over all 256 summaries. A summary equality says
nothing about program order (two writes have the same summary as one but are
not interchangeable), and an unknown cause is a separate diagnostic, never
part of the summary's equality.

Binding identity, regions and reaching definitions are planned but not yet
implemented.

See `doc/manual/api/flow.md` and `design/flow.md`.
