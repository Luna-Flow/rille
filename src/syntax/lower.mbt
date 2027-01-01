// From the parser's tree to rille's view.

///|
fn strip_at(alias_ : String) -> String {
  if alias_.has_prefix("@") {
    alias_.clamped_view(start=1).to_owned()
  } else {
    alias_
  }
}

///|
fn type_name_of_long(id : @ast.LongIdent) -> TypeName {
  match id {
    Ident(name~) => { package_alias: None, name, }
    Dot(pkg~, id~) => { package_alias: Some(strip_at(pkg)), name: id, }
  }
}

///|
/// The type of a parameter or binding, if written as a plain type name.
fn written_type(ty : @ast.Type) -> TypeName? {
  match ty {
    Name(constr_id~, ..) => Some(type_name_of_long(constr_id.id))
    _ => None
  }
}

///|
fn binders_of_pattern(pattern : @ast.Pattern, out : Array[Binder]) -> Unit {
  match pattern {
    Var(binder) => out.push({ name: binder.name, written_type: None, })
    Alias(pat~, alias_~, ..) => {
      binders_of_pattern(pat, out)
      out.push({ name: alias_.name, written_type: None, })
    }
    Constraint(pat=Var(binder), ty~, ..) =>
      out.push({ name: binder.name, written_type: written_type(ty), })
    Constraint(pat~, ..) => binders_of_pattern(pat, out)
    Tuple(pats~, ..) =>
      for p in pats {
        binders_of_pattern(p, out)
      }
    Constr(args=Some(args), ..) | SpecialConstr(args~, ..) =>
      for arg in args {
        binders_of_pattern(arg.pat, out)
      }
    Or(pat1~, ..) => binders_of_pattern(pat1, out)
    Record(fields~, ..) =>
      for f in fields {
        binders_of_pattern(f.pattern, out)
      }
    Array(pats~, ..) => {
      let (before, after) = match pats {
        Closed(items) => (items, @list.List([]))
        Open(before, after, _) => (before, after)
      }
      for item in before.concat(after) {
        if item is Pattern(p) {
          binders_of_pattern(p, out)
        }
      }
    }
    _ => ()
  }
}

///|
fn binders(pattern : @ast.Pattern) -> Array[Binder] {
  let out = []
  binders_of_pattern(pattern, out)
  out
}

///|
/// A name followed by fields, as a path; empty for anything else.
fn name_path(e : @ast.Expr) -> Array[String] {
  match e {
    Ident(id={ name: Ident(name~), .. }, ..) => [name]
    Group(expr~, ..) => name_path(expr)
    Field(record~, accessor=Label(label), ..) =>
      match name_path(record) {
        [] => []
        path => [..path, label.name]
      }
    _ => []
  }
}

///|
fn Text::guarded(self : Text, e : @ast.Expr) -> Guarded {
  let loc = e.loc()
  { expr: self.expr(e), text: self.of(loc), span: self.span(loc), }
}

///|
fn Text::optional(self : Text, e : @ast.Expr?) -> Expr? {
  match e {
    Some(x) => Some(self.expr(x))
    None => None
  }
}

///|
fn Text::arm(self : Text, case : @ast.Case) -> Arm {
  let ploc = case.pattern.loc()
  {
    pattern: self.of(ploc),
    binders: binders(case.pattern),
    arm_guard: match case.guard_ {
      Some(g) => Some(self.guarded(g))
      None => None
    },
    body: self.expr(case.body),
    span: self.span(ploc),
  }
}

///|
fn Text::steps(self : Text, exprs : Array[@ast.Expr]) -> Expr {
  Steps(exprs.map(x => self.expr(x)))
}

///|
fn Text::args(self : Text, args : @list.List[@ast.Argument]) -> Array[Guarded] {
  Array::from_iter(args.iter()).map(a => self.guarded(a.value))
}

///|
fn Text::callee(self : Text, func : @ast.Expr) -> Callee {
  match func {
    Ident(id={ name: Ident(name~), .. }, ..) => Name(name)
    Ident(id={ name: Dot(pkg~, id~), .. }, ..) =>
      Qualified(package_alias=strip_at(pkg), name=id)
    Method(type_name~, method_name~, ..) =>
      TypeMethod(
        type_name_of_long(type_name.name),
        method_name=method_name.name,
      )
    _ => Value(self.expr(func))
  }
}

///|
/// The view of an expression.
fn Text::expr(self : Text, e : @ast.Expr) -> Expr {
  match e {
    If(cond~, ifso~, ifnot~, loc~) =>
      If(
        cond=self.expr(cond),
        cond_text=self.of(cond.loc()),
        then_=self.expr(ifso),
        else_=self.optional(ifnot),
        span=self.span(loc),
      )
    Guard(cond~, otherwise~, body~, loc~, ..) =>
      Guard(
        cond=self.expr(cond),
        cond_text=self.of(cond.loc()),
        binders=match cond {
          Is(pat~, ..) => binders(pat)
          _ => []
        },
        otherwise=self.optional(otherwise),
        rest=self.expr(body),
        span=self.span(loc),
      )
    Match(expr~, cases~, loc~, ..) =>
      Match(
        scrutinee=self.expr(expr),
        scrutinee_text=self.of(expr.loc()),
        arms=Array::from_iter(cases.iter()).map(c => self.arm(c)),
        span=self.span(loc),
      )
    While(loop_cond~, loop_body~, while_else~, loc~, ..) =>
      While(
        cond=self.expr(loop_cond),
        cond_text=self.of(loop_cond.loc()),
        body=self.expr(loop_body),
        else_=self.optional(while_else),
        span=self.span(loc),
      )
    For(binders~, condition~, continue_block~, body~, for_else~, loc~, ..) =>
      For(
        init=Array::from_iter(binders.iter()).map(b => {
          ({ name: b.0.name, written_type: None, }, self.expr(b.1))
        }),
        cond=match condition {
          Some(c) => Some(self.guarded(c))
          None => None
        },
        update=Array::from_iter(continue_block.iter()).map(b => self.expr(b.1)),
        body=self.expr(body),
        else_=self.optional(for_else),
        span=self.span(loc),
      )
    ForEach(patterns~, expr~, body~, else_block~, loc~, ..) => {
      let pats = Array::from_iter(patterns.iter())
      let bound = []
      for p in pats {
        binders_of_pattern(p, bound)
      }
      ForIn(
        binders=bound,
        binders_text=pats.map(p => self.of(p.loc())).join(", "),
        iterable=self.expr(expr),
        iterable_text=self.of(expr.loc()),
        body=self.expr(body),
        else_=self.optional(else_block),
        span=self.span(loc),
      )
    }
    Try(body~, catch_~, try_else~, loc~, ..) =>
      Try(
        body=self.expr(body),
        handlers=Array::from_iter(catch_.iter()).map(c => self.arm(c)),
        else_arms=match try_else {
          Some(cases) => Array::from_iter(cases.iter()).map(c => self.arm(c))
          None => []
        },
        span=self.span(loc),
      )
    Return(return_value~, loc~) =>
      Return(
        value=match return_value {
          Some(v) => Some(self.guarded(v))
          None => None
        },
        span=self.span(loc),
      )
    Raise(err_value~, loc~) =>
      Raise(
        value=self.expr(err_value),
        value_text=self.of(err_value.loc()),
        span=self.span(loc),
      )
    Let(pattern~, expr~, body~, ..) =>
      Let(binders=binders(pattern), value=self.expr(expr), body=self.expr(body))
    LetMut(binder~, ty~, expr~, body~, ..) =>
      Let(
        binders=[
          {
            name: binder.name,
            written_type: match ty {
              Some(t) => written_type(t)
              None => None
            },
          },
        ],
        value=self.expr(expr),
        body=self.expr(body),
      )
    LetFn(name~, func~, body~, ..) =>
      LocalFns(names=[(name.name, self.span(func.loc))], body=self.expr(body))
    LetAnd(bindings~, body~, ..) =>
      LocalFns(
        names=Array::from_iter(bindings.iter()).map(b => {
          (b.0.name, self.span(b.2.loc))
        }),
        body=self.expr(body),
      )
    Function(func~, loc~) =>
      Closure(text=self.of(loc), span=self.span(func.loc))
    Sequence(exprs~, last_expr~, ..) => {
      let all = Array::from_iter(exprs.iter())
      all.push(last_expr)
      self.steps(all)
    }
    // A constructor applied to arguments is data, not a call.
    Apply(func=Constr(..), args~, ..) => Steps(self.args(args).map(a => a.expr))
    Apply(func~, args~, loc~) =>
      Call(
        callee=self.callee(func),
        callee_text=self.of(func.loc()),
        args=self.args(args),
        span=self.span(loc),
      )
    DotApply(self=receiver, method_name~, args~, loc~, ..) =>
      Call(
        callee=Method(
          receiver=self.expr(receiver),
          receiver_path=name_path(receiver),
          method_name=method_name.name,
        ),
        callee_text="\{self.of(receiver.loc())}.\{method_name.name}",
        args=self.args(args),
        span=self.span(loc),
      )
    Pipe(lhs~, rhs~, loc~) => {
      // `x |> f(a)` calls `f(x, a)`: `x` first, then `a`.
      let (func, rest) = match rhs {
        Apply(func~, args~, ..) => (func, self.args(args))
        _ => (rhs, [])
      }
      let args = [self.guarded(lhs)]
      args.append(rest)
      Call(
        callee=self.callee(func),
        callee_text=self.of(func.loc()),
        args~,
        span=self.span(loc),
      )
    }
    Infix(lhs~, rhs~, ..) => self.steps([lhs, rhs])
    Unary(expr~, ..)
    | Constraint(expr~, ..)
    | Group(expr~, ..)
    | As(expr~, ..)
    | Is(expr~, ..)
    | RegexMatch(expr~, ..)
    | Attributes(body=expr, ..)
    | TryOperator(body=expr, ..)
    | LabelledBlock(body=expr, ..)
    | Field(record=expr, ..)
    | Assign(expr~, ..) => self.expr(expr)
    Defer(expr~, body~, ..) | ErrDefer(expr~, body~, ..) =>
      self.steps([expr, body])
    Array(exprs~, ..) | Tuple(exprs~, ..) =>
      self.steps(Array::from_iter(exprs.iter()))
    ArraySpread(elems~, ..) =>
      self.steps(
        Array::from_iter(elems.iter()).map(x => {
          match x {
            Regular(v) | Spread(expr=v, ..) => v
          }
        }),
      )
    ArrayGet(array~, index~, ..) => self.steps([array, index])
    ArrayGetSlice(array~, start_index~, end_index~, ..) => {
      let parts = [array]
      if start_index is Some(x) {
        parts.push(x)
      }
      if end_index is Some(x) {
        parts.push(x)
      }
      self.steps(parts)
    }
    ArraySet(array~, index~, value~, ..)
    | ArrayAugmentedSet(array~, index~, value~, ..) =>
      self.steps([array, index, value])
    Record(fields~, ..) =>
      self.steps(Array::from_iter(fields.iter()).map(f => f.expr))
    RecordUpdate(record~, fields~, ..) => {
      let parts = [record]
      for f in fields {
        parts.push(f.expr)
      }
      self.steps(parts)
    }
    Mutate(record~, field~, ..) => self.steps([record, field])
    Interp(elems~, ..) | BytesInterp(elems~, ..) => {
      let parts = []
      for x in elems {
        if x is Expr(expr~, ..) {
          parts.push(expr)
        }
      }
      self.steps(parts)
    }
    Map(elems~, ..) =>
      self.steps(Array::from_iter(elems.iter()).map(x => x.expr))
    Break(arg=Some(arg), ..) => self.expr(arg)
    Continue(args~, ..) => self.steps(Array::from_iter(args.iter()))
    _ => Steps([])
  }
}

///|
fn Text::params(
  self : Text,
  params : @list.List[@ast.Parameter]?,
  self_type : TypeName?,
) -> Array[Binder] {
  ignore(self)
  let out = []
  guard params is Some(list) else { return out }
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
    out.push({ name: binder.name, written_type: written, })
  }
  out
}

///|
fn Text::body(self : Text, body : @ast.DeclBody) -> Body {
  match body {
    DeclBody(expr~) => Code(self.expr(expr))
    _ => Extern
  }
}

///|
/// A `#cfg` argument as a target condition: `target="t"`, and `any`, `all`
/// and `not` over such arguments. Anything else is not understood.
fn cfg_condition(prop : @attribute.Prop) -> @config.TargetCondition? {
  match prop {
    Labeled("target", String(target)) =>
      Some(@config.TargetCondition::Target(target))
    Expr(Apply(id, props)) => {
      let parts : Array[@config.TargetCondition] = []
      for p in props {
        match cfg_condition(p) {
          Some(c) => parts.push(c)
          None => return None
        }
      }
      match (id.qual, id.name) {
        (None, "any") => Some(@config.TargetCondition::Any(parts))
        (None, "all") => Some(@config.TargetCondition::All(parts))
        (None, "not") => Some(@config.TargetCondition::Not(parts))
        _ => None
      }
    }
    _ => None
  }
}

///|
/// The conjunction of the `#cfg` attributes of a definition.
fn target_gate(attrs : @list.List[@attribute.Attribute]) -> TargetGate {
  let conditions : Array[@config.TargetCondition] = []
  let raws : Array[String] = []
  for attr in attrs {
    guard attr.name() is Some("cfg") else { continue }
    raws.push(attr.raw)
    let condition = match attr.parsed {
      Some(Apply(_, props)) => {
        let parts : Array[@config.TargetCondition] = []
        let mut understood = true
        for p in props {
          match cfg_condition(p) {
            Some(c) => parts.push(c)
            None => understood = false
          }
        }
        if understood && parts.length() > 0 {
          Some(@config.TargetCondition::All(parts))
        } else {
          None
        }
      }
      _ => None
    }
    match condition {
      Some(c) => conditions.push(c)
      None => return Unreadable(attr.raw)
    }
  }
  match conditions {
    [] => Always
    [c] => When(c, raw=raws[0])
    _ => When(@config.TargetCondition::All(conditions), raw=raws.join(" "))
  }
}

///|
fn Text::items(self : Text, impls : @list.List[@ast.Impl]) -> Array[Item] {
  let out = []
  for item in impls {
    match item {
      TopFuncDef(fun_decl~, decl_body~, loc~, ..) => {
        let owner : Owner = match fun_decl.type_name {
          Some(t) => Inherent(type_name_of_long(t.name))
          None => Free
        }
        let self_type = match owner {
          Inherent(t) => Some(t)
          _ => None
        }
        out.push(
          Function({
            owner,
            name: fun_decl.name.name,
            params: self.params(fun_decl.decl_params, self_type),
            body: self.body(decl_body),
            span: self.span(loc),
            target_gate: target_gate(fun_decl.attrs),
          }),
        )
      }
      TopImpl(self_ty=Some(ty), method_name~, params~, body~, loc~, attrs~, ..) =>
        match written_type(ty) {
          Some(t) =>
            out.push(
              Function({
                owner: TraitImpl(t),
                name: method_name.name,
                params: self.params(Some(params), Some(t)),
                body: self.body(body),
                span: self.span(loc),
                target_gate: target_gate(attrs),
              }),
            )
          None => ()
        }
      TopTypeDef({ tycon, components: Record(fields~, ..), attrs, .. }) => {
        let typed = []
        for field in fields {
          match written_type(field.ty) {
            Some(t) => typed.push((field.name.label, t))
            None => ()
          }
        }
        out.push(
          Record(name=tycon, fields=typed, target_gate=target_gate(attrs)),
        )
      }
      TopUsing(pkg~, names~, attrs~, ..) => {
        let gate = target_gate(attrs)
        for entry in names {
          let (target, kind) = entry
          // `using @p { x as y }`: the binder is the local name `y`, the
          // target the name `x` in the package.
          let local_name = target.binder.name
          let name = match target.target {
            Some(label) => label.name
            None => local_name
          }
          let package_alias = strip_at(pkg.name)
          match kind {
            Value =>
              out.push(
                UsingValue(package_alias~, local_name~, name~, target_gate=gate),
              )
            Type =>
              out.push(
                UsingType(package_alias~, local_name~, name~, target_gate=gate),
              )
            Trait => ()
          }
        }
      }
      _ => ()
    }
  }
  out
}

///|
/// Parses a file and returns rille's view of it: the functions, record
/// types and `using` items, and the parser's reports.
pub fn parse(file : @source.SourceFile) -> ParsedFile {
  let (impls, reports) = @parser.parse_string(file.text, name=file.path)
  let text = Text::new(file)
  {
    path: file.path,
    items: text.items(impls),
    diagnostics: reports.map(r => {
      span: span_of(file.path, r.loc),
      message: r.msg,
    }),
  }
}
