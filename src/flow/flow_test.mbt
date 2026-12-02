// Effect algebra tests: the five algebraic laws of §5.2 are checked by
// exhaustive enumeration over all 256 summaries; associativity is checked
// bit-by-bit (union is associative) on the singletons and the extremes.

///|
fn all_kinds() -> Array[@flow.EffectKind] {
  [ReadState, WriteState, Allocate, Raise, Abort, Suspend, External, Diverge]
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
    @flow.Effect::singleton(WriteState)
    .join(@flow.Effect::singleton(Raise))
    .to_string(),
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

///|
/// Independent finite-set oracle: an 8-bit Boolean vector per summary. The
/// expected results are built from the vectors, never from `Effect::join`,
/// so a wrong union (AND, XOR, a projection, a wrong bit, ...) is rejected.
fn oracle_membership(mask : Int32) -> Array[Bool] {
  let bits = [1, 2, 4, 8, 16, 32, 64, 128]
  Array::makei(8, i => (mask & bits[i]) != 0)
}

///|
fn oracle_union(a : Array[Bool], b : Array[Bool]) -> Array[Bool] {
  Array::makei(8, i => a[i] || b[i])
}

///|
fn oracle_subset(a : Array[Bool], b : Array[Bool]) -> Bool {
  for i in 0..<8 {
    if a[i] && !b[i] {
      return false
    }
  }
  true
}

///|
// oracle: A (the mathematical definition, checked against the independent
// finite-set model over every pair of the 256 summaries)
test "Effect agrees with the finite-set oracle" {
  let effects = all_effects()
  let kinds = all_kinds()
  for i in 0..<256 {
    let a = oracle_membership(i)
    for k in 0..<8 {
      assert_eq(effects[i].may_have(kinds[k]), a[k])
    }
    for j in 0..<256 {
      let b = oracle_membership(j)
      let expected = oracle_union(a, b)
      let actual = effects[i].join(effects[j])
      for k in 0..<8 {
        assert_eq(actual.may_have(kinds[k]), expected[k])
      }
      assert_eq(effects[i].subset_of(effects[j]), oracle_subset(a, b))
    }
  }
}
