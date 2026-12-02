// The possible-effects summary algebra (DESIGN §5). A summary is a private
// bitset over eight kinds; `join` is set union, so it is commutative,
// associative and idempotent, `empty` is the unit and `unknown` (all kinds)
// is the absorbing element. An unknown cause is a separate diagnostic, never
// part of the summary's mathematical equality; and a summary equality says
// nothing about program order (DESIGN counterexample 5.5).

///|
/// A category of possible effect.
#derive(Eq, Hash, Debug)
pub(all) enum EffectKind {
  /// Reading observable state.
  ReadState
  /// Writing observable state.
  WriteState
  /// Allocating.
  Allocate
  /// Raising an error.
  Raise
  /// Aborting.
  Abort
  /// Suspending (awaiting).
  Suspend
  /// Calling an external (FFI) function.
  External
  /// Possibly not terminating.
  Diverge
}

///|
/// The name of the kind in output.
pub fn EffectKind::name(self : EffectKind) -> String {
  match self {
    ReadState => "read_state"
    WriteState => "write_state"
    Allocate => "allocate"
    Raise => "raise"
    Abort => "abort"
    Suspend => "suspend"
    External => "external"
    Diverge => "diverge"
  }
}

///|
/// A summary of possible effects: a subset of the eight kinds. `empty` is
/// the empty set, `unknown` is the whole set (the most conservative
/// summary), and `join` is set union.
#derive(Eq, Debug)
pub struct Effect {
  priv bits : Int32
}

///|
fn bit_of(kind : EffectKind) -> Int32 {
  match kind {
    ReadState => 1
    WriteState => 2
    Allocate => 4
    Raise => 8
    Abort => 16
    Suspend => 32
    External => 64
    Diverge => 128
  }
}

///|
/// The empty summary: no effect is possible.
pub fn Effect::empty() -> Effect {
  { bits: 0, }
}

///|
/// The unknown summary: every kind is possible. The most conservative
/// summary.
pub fn Effect::unknown() -> Effect {
  { bits: 255, }
}

///|
/// The summary of exactly one kind.
pub fn Effect::singleton(kind : EffectKind) -> Effect {
  { bits: bit_of(kind), }
}

///|
/// The union of two summaries.
pub fn Effect::join(self : Effect, other : Effect) -> Effect {
  { bits: self.bits | other.bits, }
}

///|
/// Whether the summary may have the kind.
pub fn Effect::may_have(self : Effect, kind : EffectKind) -> Bool {
  (self.bits & bit_of(kind)) != 0
}

///|
/// Whether this summary is a subset of the other.
pub fn Effect::subset_of(self : Effect, other : Effect) -> Bool {
  (self.bits & other.bits) == self.bits
}

///|
/// The kinds in the summary, in declaration order.
pub fn Effect::kinds(self : Effect) -> Array[EffectKind] {
  let all : Array[EffectKind] = [
    ReadState,
    WriteState,
    Allocate,
    Raise,
    Abort,
    Suspend,
    External,
    Diverge,
  ]
  all.filter(k => self.may_have(k))
}

///|
/// The kinds in the summary, comma-separated; empty for `empty`.
pub impl Show for Effect with fn output(self, logger) {
  logger.write_string(self.kinds().map(k => k.name()).join(","))
}

///|
pub extend Effect with Show::{to_string}
