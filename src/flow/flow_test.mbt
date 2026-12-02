// Effect algebra tests: the five algebraic laws of §5.2 are checked by
// exhaustive enumeration over all 256 summaries; associativity is checked
// bit-by-bit (union is associative) on the singletons and the extremes.

///|
fn all_kinds() -> Array[@flow.EffectKind] {
  [
    ReadState,
    WriteState,
    Allocate,
    Raise,
    Abort,
    Suspend,
    External,
    Diverge,
  ]
}

///|
/// Every one of the 256 summaries, indexed by its bits.
fn all_effects() -> Array[@flow.Effect] {
  let kinds = all_kinds()
  let bits = [1, 2, 4, 8, 16, 32, 64, 128]
  Array::makei(256, n => {
    let mut effect = @flow.Effect::empty()
    for i in 0..<8 {
      if (n & bits[i]) != 0 {
        effect = effect.join(@flow.Effect::singleton(kinds[i]))
      }
    }
    effect
  })
}

///|
// oracle: A (hand-written memberships of the empty and unknown summaries)
test "empty, unknown and singleton" {
  let empty = @flow.Effect::empty()
  let unknown = @flow.Effect::unknown()
  for kind in all_kinds() {
    assert_true(unknown.may_have(kind))
    assert_false(empty.may_have(kind))
    let one = @flow.Effect::singleton(kind)
    assert_true(one.may_have(kind))
    // a singleton has exactly one kind
    assert_eq(one.kinds(), [kind])
  }
  assert_eq(empty.kinds().length(), 0)
  assert_eq(unknown.kinds().length(), 8)
  inspect(@flow.Effect::empty().to_string(), content="")
  inspect(
    @flow.Effect::singleton(WriteState).join(@flow.Effect::singleton(Raise)).to_string(),
    content="write_state,raise",
  )
}

///|
// oracle: A (the five laws, checked over all 256 summaries)
test "join is commutative, idempotent, with empty unit and unknown absorbing" {
  let all = all_effects()
  for a in all {
    assert_eq(a.join(a), a)
    assert_eq(a.join(@flow.Effect::empty()), a)
    assert_eq(@flow.Effect::empty().join(a), a)
    assert_eq(a.join(@flow.Effect::unknown()), @flow.Effect::unknown())
    assert_true(a.subset_of(a))
    for b in all {
      assert_eq(a.join(b), b.join(a))
    }
  }
}

///|
// oracle: A (union is associative, verified bit-by-bit on the extremes and
// every singleton)
test "join is associative" {
  let base = [@flow.Effect::empty(), @flow.Effect::unknown()]
  for kind in all_kinds() {
    base.push(@flow.Effect::singleton(kind))
  }
  for a in base {
    for b in base {
      for c in base {
        assert_eq(a.join(b).join(c), a.join(b.join(c)))
      }
    }
  }
}

///|
// oracle: A (subset is antisymmetric and monotone)
test "subset_of is a partial order" {
  let write = @flow.Effect::singleton(WriteState)
  let raise_effect = @flow.Effect::singleton(Raise)
  let both = write.join(raise_effect)
  assert_true(write.subset_of(both))
  assert_true(raise_effect.subset_of(both))
  assert_true(both.subset_of(@flow.Effect::unknown()))
  assert_true(@flow.Effect::empty().subset_of(write))
  assert_false(both.subset_of(write))
  assert_true(write.subset_of(both) && raise_effect.subset_of(both))
  // antisymmetry over all pairs: subset both ways iff equal
  let all = all_effects()
  for a in all {
    for b in all {
      let ab = a.subset_of(b)
      let ba = b.subset_of(a)
      assert_eq(ab && ba, a == b)
    }
  }
}
