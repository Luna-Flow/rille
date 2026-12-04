// rille's view of a MoonBit file: the parts the walker and the resolver
// read, with their source text and spans. Nothing here is a parser type.

///|
/// A type as written: `T` or `@alias.T`.
#derive(Eq, Debug)
pub(all) struct TypeName {
  package_alias : String?
  name : String
}

///|
/// A name bound by a parameter, a `let` or a pattern, with its type if the
/// source writes one as a plain type name.
#derive(Eq, Debug)
pub(all) struct Binder {
  name : String
  written_type : TypeName?
}

///|
/// What a call calls, as written.
#derive(Debug)
pub(all) enum Callee {
  /// `f(...)`
  Name(String)
  /// `@alias.f(...)`
  Qualified(package_alias~ : String, name~ : String)
  /// `T::m(...)` or `@alias.T::m(...)`
  TypeMethod(TypeName, method_name~ : String)
  /// `receiver.m(...)`: the receiver is evaluated before the arguments.
  /// `receiver_path` is the receiver when it is a name followed by fields
  /// (`a.lo_` is `["a", "lo_"]`), else empty.
  Method(
    receiver~ : Expr,
    receiver_path~ : Array[String],
    method_name~ : String,
  )
  /// Any other expression in callee position.
  Value(Expr)
}

///|
/// An arm of a `match` or a handler of a `try`.
#derive(Debug)
pub(all) struct Arm {
  pattern : String
  binders : Array[Binder]
  arm_guard : Guarded?
  body : Expr
  span : @source.Span
}

///|
/// An expression with its text and span: the guard of an arm, a condition,
/// an argument or a returned value.
#derive(Debug)
pub(all) struct Guarded {
  expr : Expr
  text : String
  span : @source.Span
}

///|
/// An expression, reduced to what decides the flow. Every variant that
/// rille draws as a node has its text and span; everything else is `Steps`,
/// whose parts are evaluated in order and draw nothing themselves.
#derive(Debug)
pub(all) enum Expr {
  If(
    cond~ : Expr,
    cond_text~ : String,
    then_~ : Expr,
    else_~ : Expr?,
    span~ : @source.Span,
  )
  /// `guard cond else { otherwise }`, then `rest` with `binders` in scope.
  Guard(
    cond~ : Expr,
    cond_text~ : String,
    binders~ : Array[Binder],
    otherwise~ : Expr?,
    rest~ : Expr,
    span~ : @source.Span,
  )
  Match(
    scrutinee~ : Expr,
    scrutinee_text~ : String,
    arms~ : Array[Arm],
    span~ : @source.Span,
  )
  While(
    cond~ : Expr,
    cond_text~ : String,
    body~ : Expr,
    else_~ : Expr?,
    span~ : @source.Span,
  )
  /// `for init; cond; update { body } else { else_ }`
  For(
    init~ : Array[(Binder, Expr)],
    cond~ : Guarded?,
    update~ : Array[Expr],
    body~ : Expr,
    else_~ : Expr?,
    span~ : @source.Span,
  )
  /// `for binders in iterable { body } else { else_ }`
  ForIn(
    binders~ : Array[Binder],
    binders_text~ : String,
    iterable~ : Expr,
    iterable_text~ : String,
    body~ : Expr,
    else_~ : Expr?,
    span~ : @source.Span,
  )
  Try(
    body~ : Expr,
    handlers~ : Array[Arm],
    else_arms~ : Array[Arm],
    span~ : @source.Span,
  )
  Return(value~ : Guarded?, span~ : @source.Span)
  Raise(value~ : Expr, value_text~ : String, span~ : @source.Span)
  /// A call; the arguments are evaluated before it.
  Call(
    callee~ : Callee,
    callee_text~ : String,
    args~ : Array[Guarded],
    span~ : @source.Span,
  )
  /// `let` (or `let mut`): `value`, then `body` with `binders` in scope.
  Let(binders~ : Array[Binder], value~ : Expr, body~ : Expr)
  /// Local functions `fn g(...) { ... }`, then `body` with their names in
  /// scope.
  LocalFns(names~ : Array[(String, @source.Span)], body~ : Expr)
  /// A closure `fn (...) { ... }` or `x => ...`; not walked.
  Closure(text~ : String, span~ : @source.Span)
  /// Parts evaluated in order that are not themselves nodes.
  Steps(Array[Expr])
}

///|
/// The body of a function: its expression, or an `extern` stub.
#derive(Debug)
pub(all) enum Body {
  Code(Expr)
  Extern
}

///|
/// How a function is defined.
#derive(Eq, Debug)
pub(all) enum Owner {
  /// `fn name`
  Free
  /// `fn T::name`
  Inherent(TypeName)
  /// `impl Trait for T with name`
  TraitImpl(TypeName)
}

///|
/// The item-level target condition of a definition: its `#cfg(...)`
/// attributes. A file-level condition (`moon.pkg` `targets`) is separate and
/// chosen by the loader.
#derive(Debug)
pub(all) enum TargetGate {
  /// No `#cfg` attribute: the definition exists for every target its file is
  /// built for.
  Always
  /// The conjunction of the `#cfg` attributes, and their source text.
  When(@config.TargetCondition, raw~ : String)
  /// A `#cfg` attribute this reader does not understand, as written. Whether
  /// the definition exists for a target is unknown.
  Unreadable(String)
}

///|
/// Whether the definition exists for `target`: `None` when the condition is
/// not understood.
pub fn TargetGate::holds(self : TargetGate, target : String) -> Bool? {
  match self {
    Always => Some(true)
    When(condition, ..) => Some(condition.holds(target))
    Unreadable(_) => None
  }
}

///|
/// A function or method definition.
#derive(Debug)
pub(all) struct FunctionDef {
  owner : Owner
  name : String
  params : Array[Binder]
  body : Body
  span : @source.Span
  /// Its `#cfg` target condition.
  target_gate : TargetGate
}

///|
/// A top-level item that the resolver reads.
#derive(Debug)
pub(all) enum Item {
  Function(FunctionDef)
  /// A record type with the fields whose types are written as names, and
  /// its `#cfg` target condition.
  Record(
    name~ : String,
    fields~ : Array[(String, TypeName)],
    target_gate~ : TargetGate,
  )
  /// `using @alias { f, type T }`: local name and name in the package, and
  /// the `#cfg` target condition of the `using`.
  UsingValue(
    package_alias~ : String,
    local_name~ : String,
    name~ : String,
    target_gate~ : TargetGate,
  )
  UsingType(
    package_alias~ : String,
    local_name~ : String,
    name~ : String,
    target_gate~ : TargetGate,
  )
}

///|
/// A parsed file: its items in source order and the parser's reports.
#derive(Debug)
pub(all) struct ParsedFile {
  path : String
  items : Array[Item]
  diagnostics : Array[Diagnostic]
}
