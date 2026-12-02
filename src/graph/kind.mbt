// What a node stands for. Each kind carries the text it needs, so a node
// cannot have a field that does not belong to its kind.

///|
/// The kind of an edge, named after the part of the parent it leads into.
#derive(Eq, Hash, Debug)
pub(all) enum EdgeKind {
  /// A step of a function body, of an arm body or of a loop body.
  Body
  /// A step inside a condition or the scrutinee of a `match`.
  Cond
  /// A step of the then-branch of an `if`.
  Then
  /// A step of an `else` branch: of an `if`, a `guard`, a loop or a `try`.
  Else
  /// An arm of a `match` or a handler of a `try`.
  Arm
  /// From an arm to its guard, an `ArmGuard` test.
  Guard
  /// From a call to the body of the function it calls.
  Call
  /// A step inside the value of a `return`, `raise` or `abort`.
  Return
}

///|
/// The name of the edge kind in output.
pub fn EdgeKind::name(self : EdgeKind) -> String {
  match self {
    Body => "body"
    Cond => "cond"
    Then => "then"
    Else => "else"
    Arm => "arm"
    Guard => "guard"
    Call => "call"
    Return => "return"
  }
}

///|
/// Why a call was not resolved. Each reason says what the source does not
/// write; none of them is a guess.
#derive(Eq, Debug)
pub(all) enum Unresolved {
  /// `x.m()` where the type of `x` is not written; `candidates` are the
  /// package's methods named `m`, none of them chosen.
  UntypedReceiver(method_name~ : String, candidates~ : Array[FnKey])
  /// `x.m()` where `x` has the written type `type_name`, defined in
  /// `package`, which has no inherent method or implementation `m`: a trait
  /// method, or a type outside the module.
  MissingMethod(
    type_name~ : String,
    method_name~ : String,
    package_path~ : String,
  )
  /// A name with no definition in `package`.
  NoDefinition(name~ : String, package_path~ : String)
  /// `@alias.f` where `alias` is not imported by `package`.
  NotImported(package_alias~ : String, package_path~ : String)
  /// A package outside the module (or one that cannot be read).
  OutsideModule(package_path~ : String)
  /// A name with two or more definitions for the target.
  Ambiguous(name~ : String, definitions~ : Array[(FnKey, @source.Span)])
  /// The callee is an expression, not a name.
  ExpressionCallee
  /// The callee is an `extern` stub with no MoonBit body.
  ExternStub(FnKey)
}

///|
/// A short code for the reason, used in output.
pub fn Unresolved::code(self : Unresolved) -> String {
  match self {
    UntypedReceiver(..) => "untyped_receiver"
    MissingMethod(..) => "missing_method"
    NoDefinition(..) => "no_definition"
    NotImported(..) => "not_imported"
    OutsideModule(..) => "outside_module"
    Ambiguous(..) => "ambiguous"
    ExpressionCallee => "expression_callee"
    ExternStub(_) => "extern_stub"
  }
}

///|
/// The reason as a sentence.
pub fn Unresolved::message(self : Unresolved) -> String {
  match self {
    UntypedReceiver(method_name~, ..) =>
      "method `\{method_name}` on a value whose type is not written"
    MissingMethod(type_name~, method_name~, package_path~) =>
      "no method `\{type_name}::\{method_name}` in \{package_path} (a trait method or a type outside the module)"
    NoDefinition(name~, package_path~) =>
      "no definition of `\{name}` in \{package_path}"
    NotImported(package_alias~, package_path~) =>
      "package alias @\{package_alias} is not imported by \{package_path}"
    OutsideModule(package_path~) =>
      "package \{package_path} is outside the module or cannot be read"
    Ambiguous(name~, definitions~) =>
      "\{definitions.length()} definitions of `\{name}`"
    ExpressionCallee => "the callee is an expression"
    ExternStub(key) => "\{key} is an extern stub"
  }
}

///|
/// What became of a call.
#derive(Eq, Debug)
pub(all) enum Resolution {
  /// Resolved, and the callee's body is the child under the `call` edge.
  Expanded(FnKey)
  /// Resolved to a function already on the path from the root.
  BackEdge(FnKey)
  /// Resolved, not expanded: the depth limit was reached.
  DepthLimit(FnKey)
  /// A local function or closure binding.
  Local(name~ : String)
  /// Not resolved.
  Unresolved(Unresolved)
}

///|
/// Whether the file of a call's definition was chosen by a target condition
/// rille understands.
#derive(Eq, Debug)
pub(all) enum TargetChoice {
  /// The file has no condition, or one rille understands.
  Known
  /// The file's condition in `moon.pkg` has a form rille does not
  /// understand, so it was read for every target; the resolution may be
  /// wrong or ambiguous because of it.
  Unknown(file~ : String)
}

///|
/// The kind of a node, with the source text that belongs to it.
#derive(Eq, Debug)
pub(all) enum NodeKind {
  /// The body of a function: the entry, or a callee expanded at a call.
  Function(FnKey)
  /// `if cond { ... } else { ... }`; an `else if` is an `If` under `else`.
  If(cond~ : String)
  /// `guard cond else { ... }`.
  Guard(cond~ : String)
  /// `match scrutinee { ... }`; its arms are `Arm` nodes.
  Match(scrutinee~ : String)
  /// An arm of a `match` or a handler of a `try`, by its pattern. An arm
  /// with a guard has its `ArmGuard` as the child under the `guard` edge.
  Arm(pattern~ : String)
  /// The guard of an arm, `pat if cond => ...`: a test made after the
  /// pattern matched; when it fails, the next arm is tried.
  ArmGuard(cond~ : String)
  /// `while cond { ... }`.
  While(cond~ : String)
  /// `for init; cond; update { ... }`; `cond` is `None` when not written.
  For(cond~ : String?)
  /// `for binders in iterable { ... }`.
  ForIn(binders~ : String, iterable~ : String)
  /// `try { ... } catch { ... }`.
  Try
  /// `return` with its value, `None` for a bare `return`.
  Return(value~ : String?)
  /// `raise value`, and `fail(value)`.
  Raise(value~ : String)
  /// `abort(args)`.
  Abort(args~ : String)
  /// `panic()`.
  Panic
  /// A call: the callee as written, what became of it, and whether the
  /// file of its definition was chosen by a known target condition.
  Call(callee~ : String, resolution~ : Resolution, target~ : TargetChoice)
  /// A closure or a local function, by its text; its body is not walked.
  Closure(text~ : String)
}

///|
/// The name of the kind in output.
pub fn NodeKind::name(self : NodeKind) -> String {
  match self {
    Function(_) => "fn"
    If(..) => "if"
    Guard(..) => "guard"
    Match(..) => "match"
    Arm(..) => "arm"
    ArmGuard(..) => "arm_guard"
    While(..) => "while"
    For(..) => "for"
    ForIn(..) => "for_in"
    Try => "try"
    Return(..) => "return"
    Raise(..) => "raise"
    Abort(..) => "abort"
    Panic => "panic"
    Call(..) => "call"
    Closure(..) => "closure"
  }
}

///|
/// Whether the node is a test: a point where the flow branches.
pub fn NodeKind::is_test(self : NodeKind) -> Bool {
  match self {
    If(..)
    | Guard(..)
    | Match(..)
    | ArmGuard(..)
    | While(..)
    | For(..)
    | ForIn(..)
    | Try => true
    Function(_)
    | Arm(..)
    | Return(..)
    | Raise(..)
    | Abort(..)
    | Panic
    | Call(..)
    | Closure(..) => false
  }
}

///|
/// Whether the node leaves the function early.
pub fn NodeKind::is_exit(self : NodeKind) -> Bool {
  match self {
    Return(..) | Raise(..) | Abort(..) | Panic => true
    Function(_)
    | If(..)
    | Guard(..)
    | Match(..)
    | Arm(..)
    | ArmGuard(..)
    | While(..)
    | For(..)
    | ForIn(..)
    | Try
    | Call(..)
    | Closure(..) => false
  }
}

///|
/// A defensive copy of an unresolved call that owns its mutable arrays, so a
/// later mutation of the original arrays cannot change a stored graph or
/// snapshot.
pub fn Unresolved::copy(self : Unresolved) -> Unresolved {
  match self {
    UntypedReceiver(method_name~, candidates~) =>
      UntypedReceiver(method_name~, candidates=candidates.copy())
    Ambiguous(name~, definitions~) =>
      Ambiguous(name~, definitions=definitions.copy())
    other => other
  }
}

///|
/// A defensive copy of a resolution that owns the mutable arrays nested in
/// an unresolved call.
pub fn Resolution::copy(self : Resolution) -> Resolution {
  match self {
    Unresolved(reason) => Unresolved(reason.copy())
    other => other
  }
}

///|
/// A defensive copy of a node kind that owns the mutable arrays nested in a
/// call resolution.
pub fn NodeKind::copy(self : NodeKind) -> NodeKind {
  match self {
    Call(callee~, resolution~, target~) =>
      Call(callee~, resolution=resolution.copy(), target~)
    other => other
  }
}
