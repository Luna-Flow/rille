// A parser-free semantic projection: the practical subset of S07, S08 and
// S09. Only this package imports `moonbitlang/parser`; every type here is
// rille's own and may be consumed by packages that never see the parser.
//
// The projection is deliberately not a full expression language. A
// construct whose meaning rille does not analyze is `Unsupported` with its
// source span; it is never lowered to an empty step.

///|
/// A lexical binding, identified by the function ordinal in the file and a
/// monotonically increasing binder ordinal. The name is display data.
#derive(Eq, Hash, Debug)
pub struct BindingId {
  function_ordinal : Int32
  binder_ordinal : Int32
}

///|
pub fn BindingId::new(
  function_ordinal~ : Int32,
  binder_ordinal~ : Int32,
) -> BindingId {
  { function_ordinal, binder_ordinal, }
}

///|
#derive(Debug)
pub struct SemBinder {
  simple_name : Bool
  id : BindingId
  name : String
  written_type : TypeName?
  mutable : Bool
  span : @source.Span
}

///|
pub fn SemBinder::simple_name(self : SemBinder) -> Bool {
  self.simple_name
}

///|
pub fn SemBinder::id(self : SemBinder) -> BindingId {
  self.id
}

///|
pub fn SemBinder::name(self : SemBinder) -> String {
  self.name
}

///|
pub fn SemBinder::mutable(self : SemBinder) -> Bool {
  self.mutable
}

///|
pub fn SemBinder::written_type(self : SemBinder) -> TypeName? {
  self.written_type
}

///|
/// A semantic expression. Every variant carries its source span.
#derive(Debug)
pub(all) enum SemExpr {
  BoolLit(value~ : Bool, span~ : @source.Span)
  Unit(span~ : @source.Span)
  /// A variable reference. `binding` is `None` for a free or global name.
  Var(binding~ : BindingId?, name~ : String, span~ : @source.Span)
  Let(
    bindings~ : Array[SemBinder],
    value~ : SemExpr,
    body~ : SemExpr,
    span~ : @source.Span,
  )
  /// A local assignment, including a mutable `let`. `augmented` records
  /// `+=` and friends; the exact arithmetic is not analyzed.
  Assign(
    binding~ : BindingId?,
    name~ : String,
    value~ : SemExpr,
    augmented~ : Bool,
    span~ : @source.Span,
  )
  Seq(items~ : Array[SemExpr], span~ : @source.Span)
  If(
    cond~ : SemExpr,
    cond_text~ : String,
    then_~ : SemExpr,
    else_~ : SemExpr?,
    span~ : @source.Span,
  )
  Guard(
    cond~ : SemExpr,
    cond_text~ : String,
    binders~ : Array[SemBinder],
    otherwise~ : SemExpr?,
    rest~ : SemExpr,
    span~ : @source.Span,
  )
  While(
    cond~ : SemExpr,
    cond_text~ : String,
    body~ : SemExpr,
    else_~ : SemExpr?,
    span~ : @source.Span,
  )
  For(
    init~ : Array[(SemBinder, SemExpr)],
    cond~ : SemExpr?,
    cond_text~ : String,
    update~ : Array[SemExpr],
    body~ : SemExpr,
    else_~ : SemExpr?,
    span~ : @source.Span,
  )
  ForIn(
    binders~ : Array[SemBinder],
    iterable~ : SemExpr,
    iterable_text~ : String,
    body~ : SemExpr,
    else_~ : SemExpr?,
    span~ : @source.Span,
  )
  Return(value~ : SemExpr?, span~ : @source.Span)
  Raise(value~ : SemExpr, span~ : @source.Span)
  And(lhs~ : SemExpr, rhs~ : SemExpr, span~ : @source.Span)
  Or(lhs~ : SemExpr, rhs~ : SemExpr, span~ : @source.Span)
  Not(value~ : SemExpr, span~ : @source.Span)
  /// A call. `receiver` is present for `x.m(...)`; arguments are evaluated
  /// after the receiver. The call's effects are unknown.
  Call(
    callee~ : String,
    receiver~ : SemExpr?,
    args~ : Array[SemExpr],
    span~ : @source.Span,
  )
  /// A construct with no boolean structure rille analyzes, but whose parts
  /// are retained for evaluation order and effects.
  Opaque(
    kind~ : String,
    text~ : String,
    parts~ : Array[SemExpr],
    span~ : @source.Span,
  )
  /// A construct rille does not model. It is explicit, with its span.
  Unsupported(
    kind~ : String,
    text~ : String,
    parts~ : Array[SemExpr],
    span~ : @source.Span,
  )
  Closure(text~ : String, span~ : @source.Span)
}

///|
/// The body of a semantic function.
#derive(Debug)
pub(all) enum SemBody {
  Code(SemExpr)
  Extern
}

///|
/// A function with its semantic body.
#derive(Debug)
pub struct SemFunction {
  owner : Owner
  name : String
  params : Array[SemBinder]
  body : SemBody
  span : @source.Span
}

///|
pub fn SemFunction::name(self : SemFunction) -> String {
  self.name
}

///|
pub fn SemFunction::owner(self : SemFunction) -> Owner {
  self.owner
}

///|
pub fn SemFunction::params(self : SemFunction) -> Array[SemBinder] {
  self.params.copy()
}

///|
pub fn SemFunction::body(self : SemFunction) -> SemBody {
  self.body
}

///|
pub fn SemFunction::span(self : SemFunction) -> @source.Span {
  self.span
}

///|
/// A file's semantic functions and the parser's reports.
#derive(Debug)
pub struct ParsedSemanticFile {
  path : String
  functions : Array[SemFunction]
  diagnostics : Array[Diagnostic]
}

///|
pub fn ParsedSemanticFile::path(self : ParsedSemanticFile) -> String {
  self.path
}

///|
pub fn ParsedSemanticFile::functions(
  self : ParsedSemanticFile,
) -> Iter[SemFunction] {
  self.functions.iter()
}

///|
pub fn ParsedSemanticFile::diagnostics(
  self : ParsedSemanticFile,
) -> Iter[Diagnostic] {
  self.diagnostics.iter()
}

///|
priv struct SemLower {
  text : Text
  mut next_binder : Int32
  function_ordinal : Int32
}

///|
fn SemLower::fresh_binder(
  self : SemLower,
  name : String,
  written_type : TypeName?,
  mutable : Bool,
  span : @source.Span,
  simple_name~ : Bool = true,
) -> SemBinder {
  let id = BindingId::new(
    function_ordinal=self.function_ordinal,
    binder_ordinal=self.next_binder,
  )
  self.next_binder += 1
  { id, name, written_type, mutable, span, simple_name, }
}

///|
fn SemLower::span(self : SemLower, loc : @basic.Location) -> @source.Span {
  self.text.span(loc)
}

///|
fn SemLower::text_of(self : SemLower, loc : @basic.Location) -> String {
  self.text.of(loc)
}

///|
fn lookup_binding(
  env : @list.List[(String, BindingId)],
  name : String,
) -> BindingId? {
  for entry in env {
    if entry.0 == name {
      return Some(entry.1)
    }
  }
  None
}

///|
fn long_name(id : @ast.LongIdent) -> String {
  match id {
    Ident(name~) => name
    Dot(pkg~, id~) => pkg + "." + id
  }
}

///|
/// Lowers a pattern's binders and extends the environment. The span of a
/// binder is its own location when the pattern gives one.
fn SemLower::bind_pattern(
  self : SemLower,
  pattern : @ast.Pattern,
  env : @list.List[(String, BindingId)],
  mutable : Bool,
) -> (Array[SemBinder], @list.List[(String, BindingId)]) {
  let names = binders(pattern)
  let out : Array[SemBinder] = []
  let mut scope = env
  for binder in names {
    let span = match pattern {
      Var(b) if b.name == binder.name => self.span(b.loc)
      _ => self.span(pattern.loc())
    }
    let simple_name = match pattern {
      Var(b) => b.name == binder.name
      _ => false
    }
    let sem = self.fresh_binder(
      binder.name,
      binder.written_type,
      mutable,
      span,
      simple_name~,
    )
    out.push(sem)
    scope = scope.prepend((sem.name, sem.id))
  }
  (out, scope)
}

///|
fn SemLower::bind_single(
  self : SemLower,
  binder : @ast.Binder,
  written_type : TypeName?,
  env : @list.List[(String, BindingId)],
  mutable : Bool,
) -> (SemBinder, @list.List[(String, BindingId)]) {
  let sem = self.fresh_binder(
    binder.name,
    written_type,
    mutable,
    self.span(binder.loc),
  )
  (sem, env.prepend((sem.name, sem.id)))
}

///|
fn SemLower::parts(
  self : SemLower,
  exprs : Array[@ast.Expr],
  env : @list.List[(String, BindingId)],
) -> Array[SemExpr] {
  exprs.map(e => self.expr(e, env))
}

///|
/// The view of one expression under a lexical environment.
fn SemLower::expr(
  self : SemLower,
  e : @ast.Expr,
  env : @list.List[(String, BindingId)],
) -> SemExpr {
  let loc = e.loc()
  let span = self.span(loc)
  let text = self.text_of(loc)
  match e {
    Constant(c~, ..) =>
      match c {
        Bool(value) => BoolLit(value~, span~)
        _ => Opaque(kind="literal", text~, parts=[], span~)
      }
    Unit(..) => Unit(span~)
    Ident(id~, ..) => {
      let name = long_name(id.name)
      let binding = match id.name {
        Ident(name~) => lookup_binding(env, name)
        Dot(..) => None
      }
      Var(binding~, name~, span~)
    }
    If(cond~, ifso~, ifnot~, ..) =>
      If(
        cond=self.expr(cond, env),
        cond_text=self.text_of(cond.loc()),
        then_=self.expr(ifso, env),
        else_=match ifnot {
          Some(x) => Some(self.expr(x, env))
          None => None
        },
        span~,
      )
    Guard(cond~, otherwise~, body~, ..) => {
      let (bound, inner) = match cond {
        Is(pat~, ..) => self.bind_pattern(pat, env, false)
        _ => ([], env)
      }
      Guard(
        cond=self.expr(cond, env),
        cond_text=self.text_of(cond.loc()),
        binders=bound,
        otherwise=match otherwise {
          Some(x) => Some(self.expr(x, env))
          None => None
        },
        rest=self.expr(body, inner),
        span~,
      )
    }
    While(loop_cond~, loop_body~, while_else~, ..) =>
      While(
        cond=self.expr(loop_cond, env),
        cond_text=self.text_of(loop_cond.loc()),
        body=self.expr(loop_body, env),
        else_=match while_else {
          Some(x) => Some(self.expr(x, env))
          None => None
        },
        span~,
      )
    For(binders~, condition~, continue_block~, body~, for_else~, ..) => {
      let init : Array[(SemBinder, SemExpr)] = []
      let mut inner = env
      for pair in binders {
        let value = self.expr(pair.1, inner)
        let (binding, scope) = self.bind_single(pair.0, None, inner, false)
        init.push((binding, value))
        inner = scope
      }
      let update = []
      for pair in continue_block {
        update.push(self.expr(pair.1, inner))
      }
      For(
        init~,
        cond=match condition {
          Some(c) => Some(self.expr(c, inner))
          None => None
        },
        cond_text=match condition {
          Some(c) => self.text_of(c.loc())
          None => ""
        },
        update~,
        body=self.expr(body, inner),
        else_=match for_else {
          Some(x) => Some(self.expr(x, inner))
          None => None
        },
        span~,
      )
    }
    ForEach(patterns~, expr~, body~, else_block~, ..) => {
      let iterable = self.expr(expr, env)
      let bound : Array[SemBinder] = []
      let mut inner = env
      for pattern in patterns {
        let (binders, scope) = self.bind_pattern(pattern, inner, false)
        bound.append(binders)
        inner = scope
      }
      ForIn(
        binders=bound,
        iterable~,
        iterable_text=self.text_of(expr.loc()),
        body=self.expr(body, inner),
        else_=match else_block {
          Some(x) => Some(self.expr(x, inner))
          None => None
        },
        span~,
      )
    }
    Return(return_value~, ..) =>
      Return(
        value=match return_value {
          Some(v) => Some(self.expr(v, env))
          None => None
        },
        span~,
      )
    Raise(err_value~, ..) => Raise(value=self.expr(err_value, env), span~)
    Sequence(exprs~, last_expr~, ..) => {
      let items = self.parts(Array::from_iter(exprs.iter()), env)
      items.push(self.expr(last_expr, env))
      Seq(items~, span~)
    }
    Let(pattern~, expr~, body~, ..) => {
      let value = self.expr(expr, env)
      let (bound, inner) = self.bind_pattern(pattern, env, false)
      Let(bindings=bound, value~, body=self.expr(body, inner), span~)
    }
    LetMut(binder~, ty~, expr~, body~, ..) => {
      let value = self.expr(expr, env)
      let written = match ty {
        Some(t) => written_type(t)
        None => None
      }
      let (bound, inner) = self.bind_single(binder, written, env, true)
      Let(bindings=[bound], value~, body=self.expr(body, inner), span~)
    }
    Assign(var_~, expr~, augmented_by~, ..) => {
      let value = self.expr(expr, env)
      let name = long_name(var_.name)
      let binding = match var_.name {
        Ident(name~) => lookup_binding(env, name)
        Dot(..) => None
      }
      Assign(binding~, name~, value~, augmented=augmented_by is Some(_), span~)
    }
    LetFn(name~, body~, ..) =>
      Unsupported(
        kind="local_function",
        text="\{name.name}",
        parts=[
          self.expr(
            body,
            env.prepend(
              (
                name.name,
                BindingId::new(
                  function_ordinal=self.function_ordinal,
                  binder_ordinal=-1,
                ),
              ),
            ),
          ),
        ],
        span~,
      )
    LetAnd(bindings~, body~, ..) => {
      let names = Array::from_iter(bindings.iter()).map(b => b.0.name)
      let mut inner = env
      for name in names {
        inner = inner.prepend(
          (
            name,
            BindingId::new(
              function_ordinal=self.function_ordinal,
              binder_ordinal=-1,
            ),
          ),
        )
      }
      Unsupported(kind="let_and", text~, parts=[self.expr(body, inner)], span~)
    }
    Match(..) => Unsupported(kind="match", text~, parts=[], span~)
    Try(..) => Unsupported(kind="try", text~, parts=[], span~)
    Function(..) => Closure(text~, span~)
    Apply(func~, args~, ..) => {
      let arg_exprs = Array::from_iter(args.iter()).map(a => {
        self.expr(a.value, env)
      })
      match func {
        Constr(..) => Opaque(kind="constructor", text~, parts=arg_exprs, span~)
        _ =>
          Call(
            callee=self.text_of(func.loc()),
            receiver=None,
            args=arg_exprs,
            span~,
          )
      }
    }
    DotApply(self=receiver, method_name~, args~, ..) => {
      let args = Array::from_iter(args.iter()).map(a => self.expr(a.value, env))
      Call(
        callee=method_name.name,
        receiver=Some(self.expr(receiver, env)),
        args~,
        span~,
      )
    }
    Pipe(lhs~, rhs~, ..) => {
      let (callee, initial_args) = match rhs {
        Apply(func~, args~, ..) =>
          (
            self.text_of(func.loc()),
            Array::from_iter(args.iter()).map(a => self.expr(a.value, env)),
          )
        _ => (self.text_of(rhs.loc()), [])
      }
      let args = [self.expr(lhs, env), ..initial_args]
      Call(callee~, receiver=None, args~, span~)
    }
    Infix(op~, lhs~, rhs~, ..) =>
      match op.name {
        Ident(name~) if name == "&&" =>
          And(lhs=self.expr(lhs, env), rhs=self.expr(rhs, env), span~)
        Ident(name~) if name == "||" =>
          Or(lhs=self.expr(lhs, env), rhs=self.expr(rhs, env), span~)
        _ =>
          Opaque(
            kind="infix",
            text~,
            parts=[self.expr(lhs, env), self.expr(rhs, env)],
            span~,
          )
      }
    Unary(op~, expr~, ..) =>
      match op.name {
        Ident(name~) if name == "!" => Not(value=self.expr(expr, env), span~)
        _ => Opaque(kind="unary", text~, parts=[self.expr(expr, env)], span~)
      }
    Implies(lhs~, rhs~, ..) =>
      Or(
        lhs=Not(value=self.expr(lhs, env), span~),
        rhs=self.expr(rhs, env),
        span~,
      )
    Constraint(expr~, ..)
    | Group(expr~, ..)
    | As(expr~, ..)
    | LabelledBlock(body=expr, ..)
    | Attributes(body=expr, ..)
    | TryOperator(body=expr, ..) => self.expr(expr, env)
    Field(record~, ..) =>
      Opaque(kind="field", text~, parts=[self.expr(record, env)], span~)
    Is(expr~, ..) =>
      Opaque(kind="is_pattern", text~, parts=[self.expr(expr, env)], span~)
    Array(exprs~, ..) | Tuple(exprs~, ..) =>
      Opaque(
        kind="aggregate",
        text~,
        parts=self.parts(Array::from_iter(exprs.iter()), env),
        span~,
      )
    ArrayGet(array~, index~, ..) =>
      Opaque(
        kind="array_get",
        text~,
        parts=[self.expr(array, env), self.expr(index, env)],
        span~,
      )
    ArraySet(array~, index~, value~, ..)
    | ArrayAugmentedSet(array~, index~, value~, ..) =>
      Opaque(
        kind="array_set",
        text~,
        parts=[
          self.expr(array, env),
          self.expr(index, env),
          self.expr(value, env),
        ],
        span~,
      )
    Record(fields~, ..) =>
      Opaque(
        kind="record",
        text~,
        parts=self.parts(Array::from_iter(fields.iter()).map(f => f.expr), env),
        span~,
      )
    _ => Unsupported(kind="expression", text~, parts=[], span~)
  }
}

///|
/// Parses a file into the semantic subset. Parser diagnostics are returned
/// alongside the projection, never used to drop a definition silently.
pub fn parse_semantic(file : @source.SourceFile) -> ParsedSemanticFile {
  let (impls, reports) = @parser.parse_string(file.text, name=file.path)
  let functions : Array[SemFunction] = []
  let mut ordinal = 0
  for item in impls {
    match item {
      TopFuncDef(fun_decl~, decl_body~, loc~, ..) => {
        let lower : SemLower = {
          text: Text::new(file),
          next_binder: 0,
          function_ordinal: ordinal,
        }
        let owner : Owner = match fun_decl.type_name {
          Some(t) => Inherent(type_name_of_long(t.name))
          None => Free
        }
        let self_type = match owner {
          Inherent(t) => Some(t)
          _ => None
        }
        let params : Array[SemBinder] = []
        let mut env : @list.List[(String, BindingId)] = @list.List([])
        match fun_decl.decl_params {
          Some(list) =>
            for param in list {
              let (binder, ty) = match param {
                DiscardPositional(..) => continue
                Positional(binder~, ty~)
                | Labelled(binder~, ty~)
                | Optional(binder~, ty~, ..)
                | QuestionOptional(binder~, ty~) => (binder, ty)
              }
              let written = match ty {
                Some(t) => written_type(t)
                None => if binder.name == "self" { self_type } else { None }
              }
              let sem = lower.fresh_binder(
                binder.name,
                written,
                false,
                lower.span(binder.loc),
              )
              params.push(sem)
              env = env.prepend((sem.name, sem.id))
            }
          None => ()
        }
        let body = match decl_body {
          DeclBody(expr~) => SemBody::Code(lower.expr(expr, env))
          _ => SemBody::Extern
        }
        functions.push({
          owner,
          name: fun_decl.name.name,
          params,
          body,
          span: lower.span(loc),
        })
        ordinal += 1
      }
      _ => ()
    }
  }
  {
    path: file.path,
    functions,
    diagnostics: reports.map(r => {
      span: span_of(file.path, r.loc),
      message: r.msg,
    }),
  }
}

///|
/// The source span of a semantic expression.
pub fn SemExpr::span(self : SemExpr) -> @source.Span {
  match self {
    BoolLit(span~, ..)
    | Unit(span~)
    | Var(span~, ..)
    | Let(span~, ..)
    | Assign(span~, ..)
    | Seq(span~, ..)
    | If(span~, ..)
    | Guard(span~, ..)
    | While(span~, ..)
    | For(span~, ..)
    | ForIn(span~, ..)
    | Return(span~, ..)
    | Raise(span~, ..)
    | And(span~, ..)
    | Or(span~, ..)
    | Not(span~, ..)
    | Call(span~, ..)
    | Opaque(span~, ..)
    | Unsupported(span~, ..)
    | Closure(span~, ..) => span
  }
}
