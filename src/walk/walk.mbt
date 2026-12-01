// The walk: from rille's view of a function body to a decision graph, a
// fold over the view through `@graph.GraphBuilder`.
//
// Order: nodes are added in the order the flow meets them. In `f(a, b)` the
// steps inside `a` and `b` come before the call; in `x.m(a)` the steps
// inside `x`, then `a`, then the call. The steps inside a condition hang
// under the test's `cond` edge, after the test in pre-order.

///|
/// Drawing a graph failed.
pub suberror DrawError {
  /// The entry could not be resolved in its package.
  Entry(@graph.Unresolved)
  /// The entry is an `extern` stub: it has no body to walk.
  ExternEntry(@graph.FnKey)
  /// The builder refused a node: a defect of the walk.
  Build(@graph.GraphError)
}

///|
pub impl Show for DrawError with fn output(self, logger) {
  match self {
    Entry(reason) => logger.write_string(reason.message())
    ExternEntry(key) => logger.write_string("\{key} is an extern stub")
    Build(e) => logger.write_string("graph: \{e}")
  }
}

///|
/// What a name is bound to inside a function.
priv enum Binding {
  /// A value, with its type if the source writes it.
  Value(@resolve.WrittenType?)
  /// A local function.
  LocalFn
}

///|
/// The function being walked and the path that reached it.
priv struct Frame {
  def : @resolve.Definition
  scope : @list.List[(String, Binding)]
  /// The functions on the path from the root, this one included.
  stack : @list.List[@graph.FnKey]
  /// Call expansions from the root to this function.
  depth : Int32
}

///|
fn Frame::bind(self : Frame, binders : Array[@syntax.Binder]) -> Frame {
  let mut scope = self.scope
  for b in binders {
    let written = match b.written_type {
      Some(name) => Some(@resolve.WrittenType::new(home=self.def.home, name~))
      None => None
    }
    scope = scope.prepend((b.name, Value(written)))
  }
  { ..self, scope, }
}

///|
fn Frame::lookup(self : Frame, name : String) -> Binding? {
  for entry in self.scope {
    if entry.0 == name {
      return Some(entry.1)
    }
  }
  None
}

///|
priv struct Walker {
  resolver : @resolve.Resolver
  builder : @graph.GraphBuilder
  max_depth : Int32
}

///|
fn Walker::add(
  self : Walker,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
  kind : @graph.NodeKind,
  span : @source.Span,
) -> @graph.NodeId raise @graph.GraphError {
  self.builder.add(parent, edge, kind, span)
}

///|
fn Walker::walk_opt(
  self : Walker,
  e : @syntax.Expr?,
  frame : Frame,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
) -> Unit raise @graph.GraphError {
  match e {
    Some(x) => self.walk(x, frame, parent, edge)
    None => ()
  }
}

///|
/// Adds the nodes of `e` under `parent`, each with an edge of kind `edge`.
fn Walker::walk(
  self : Walker,
  e : @syntax.Expr,
  frame : Frame,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
) -> Unit raise @graph.GraphError {
  match e {
    If(cond~, cond_text~, then_~, else_~, span~) => {
      let node = self.add(parent, edge, If(cond=cond_text), span)
      self.walk(cond, frame, node, Cond)
      self.walk(then_, frame, node, Then)
      self.walk_opt(else_, frame, node, Else)
    }
    Guard(cond~, cond_text~, binders~, otherwise~, rest~, span~) => {
      let node = self.add(parent, edge, Guard(cond=cond_text), span)
      self.walk(cond, frame, node, Cond)
      self.walk_opt(otherwise, frame, node, Else)
      self.walk(rest, frame.bind(binders), parent, edge)
    }
    Match(scrutinee~, scrutinee_text~, arms~, span~) => {
      let node = self.add(parent, edge, Match(scrutinee=scrutinee_text), span)
      self.walk(scrutinee, frame, node, Cond)
      for arm in arms {
        self.walk_arm(arm, frame, node, Arm)
      }
    }
    While(cond~, cond_text~, body~, else_~, span~) => {
      let node = self.add(parent, edge, While(cond=cond_text), span)
      self.walk(cond, frame, node, Cond)
      self.walk(body, frame, node, Body)
      self.walk_opt(else_, frame, node, Else)
    }
    For(init~, cond~, update~, body~, else_~, span~) => {
      for pair in init {
        self.walk(pair.1, frame, parent, edge)
      }
      let inner = frame.bind(init.map(pair => pair.0))
      let text = match cond {
        Some(c) => Some(c.text)
        None => None
      }
      let node = self.add(parent, edge, For(cond=text), span)
      match cond {
        Some(c) => self.walk(c.expr, inner, node, Cond)
        None => ()
      }
      self.walk(body, inner, node, Body)
      for u in update {
        self.walk(u, inner, node, Body)
      }
      self.walk_opt(else_, inner, node, Else)
    }
    ForIn(
      binders~,
      binders_text~,
      iterable~,
      iterable_text~,
      body~,
      else_~,
      span~,
    ) => {
      let node = self.add(
        parent,
        edge,
        ForIn(binders=binders_text, iterable=iterable_text),
        span,
      )
      self.walk(iterable, frame, node, Cond)
      self.walk(body, frame.bind(binders), node, Body)
      self.walk_opt(else_, frame, node, Else)
    }
    Try(body~, handlers~, else_arms~, span~) => {
      let node = self.add(parent, edge, Try, span)
      self.walk(body, frame, node, Body)
      for arm in handlers {
        self.walk_arm(arm, frame, node, Arm)
      }
      for arm in else_arms {
        self.walk_arm(arm, frame, node, Else)
      }
    }
    Return(value~, span~) => {
      let text = match value {
        Some(v) => Some(v.text)
        None => None
      }
      let node = self.add(parent, edge, Return(value=text), span)
      match value {
        Some(v) => self.walk(v.expr, frame, node, Return)
        None => ()
      }
    }
    Raise(value~, value_text~, span~) => {
      let node = self.add(parent, edge, Raise(value=value_text), span)
      self.walk(value, frame, node, Return)
    }
    Let(binders~, value~, body~) => {
      self.walk(value, frame, parent, edge)
      self.walk(body, frame.bind(binders), parent, edge)
    }
    LocalFns(names~, body~) => {
      let mut scope = frame.scope
      for pair in names {
        ignore(self.add(parent, edge, Closure(text=pair.0), pair.1))
        scope = scope.prepend((pair.0, LocalFn))
      }
      self.walk(body, { ..frame, scope, }, parent, edge)
    }
    Closure(text~, span~) =>
      ignore(self.add(parent, edge, Closure(text~), span))
    Steps(parts) =>
      for part in parts {
        self.walk(part, frame, parent, edge)
      }
    Call(callee~, callee_text~, args~, span~) =>
      self.walk_call(callee, callee_text, args, span, frame, parent, edge)
  }
}

///|
fn Walker::walk_arm(
  self : Walker,
  arm : @syntax.Arm,
  frame : Frame,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
) -> Unit raise @graph.GraphError {
  let arm_guard = match arm.arm_guard {
    Some(g) => Some(g.text)
    None => None
  }
  let node = self.add(
    parent,
    edge,
    Arm(pattern=arm.pattern, arm_guard~),
    arm.span,
  )
  let inner = frame.bind(arm.binders)
  match arm.arm_guard {
    Some(g) => self.walk(g.expr, inner, node, Guard)
    None => ()
  }
  self.walk(arm.body, inner, node, Body)
}

///|
/// The exit a call of `name` makes, when the package does not define it.
fn Walker::exit_of(
  self : Walker,
  frame : Frame,
  name : String,
  args : String,
) -> @graph.NodeKind? {
  if frame.lookup(name) is Some(_) ||
    self.resolver.defines(home=frame.def.home, name~) {
    return None
  }
  match name {
    "abort" => Some(Abort(args~))
    "panic" => Some(Panic)
    "fail" => Some(Raise(value=args))
    _ => None
  }
}

///|
fn Walker::walk_call(
  self : Walker,
  callee : @syntax.Callee,
  callee_text : String,
  args : Array[@syntax.Guarded],
  span : @source.Span,
  frame : Frame,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
) -> Unit raise @graph.GraphError {
  // `abort`, `panic` and `fail` leave the function: the exit node first,
  // the steps inside its arguments under it.
  if callee is Name(name) {
    let text = args.map(a => a.text).join(", ")
    match self.exit_of(frame, name, text) {
      Some(kind) => {
        let node = self.add(parent, edge, kind, span)
        for a in args {
          self.walk(a.expr, frame, node, Return)
        }
        return
      }
      None => ()
    }
  }
  let home = frame.def.home
  let resolved : Result[@resolve.Definition, @graph.Resolution] = match callee {
    Name(name) =>
      if frame.lookup(name) is Some(_) {
        Err(Local(name~))
      } else {
        self.resolver.function(home~, name~).map_err(r => Unresolved(r))
      }
    Qualified(package_alias~, name~) =>
      self.resolver
      .qualified(home~, package_alias~, name~)
      .map_err(r => Unresolved(r))
    TypeMethod(type_name, method_name~) =>
      self.resolver
      .type_method(
        @resolve.WrittenType::new(home~, name=type_name),
        method_name~,
      )
      .map_err(r => Unresolved(r))
    Method(receiver~, receiver_path~, method_name~) => {
      self.walk(receiver, frame, parent, edge)
      match self.type_of(frame, receiver_path) {
        Some(ty) =>
          self.resolver
          .type_method(ty, method_name~)
          .map_err(r => Unresolved(r))
        None =>
          Err(
            Unresolved(
              UntypedReceiver(
                method_name~,
                candidates=self.resolver.methods_named(home~, method_name~),
              ),
            ),
          )
      }
    }
    Value(func) => {
      self.walk(func, frame, parent, edge)
      Err(Unresolved(ExpressionCallee))
    }
  }
  for a in args {
    self.walk(a.expr, frame, parent, edge)
  }
  match resolved {
    Err(resolution) => {
      // An ambiguous name may come from a file read for every target
      // because its condition is unknown: say so.
      let target : @graph.TargetChoice = match resolution {
        Unresolved(Ambiguous(definitions~, ..)) => {
          let mut choice : @graph.TargetChoice = Known
          for d in definitions {
            let t = self.resolver.file_target(file=d.1.file)
            if t is Unknown(_) {
              choice = t
              break
            }
          }
          choice
        }
        _ => Known
      }
      ignore(
        self.add(
          parent,
          edge,
          Call(callee=callee_text, resolution~, target~),
          span,
        ),
      )
    }
    Ok(def) => self.call(def, callee_text, span, frame, parent, edge)
  }
}

///|
/// The written type of a name followed by fields, if the source states it:
/// the name's written type, then each field's declared type.
fn Walker::type_of(
  self : Walker,
  frame : Frame,
  path : Array[String],
) -> @resolve.WrittenType? {
  guard path is [name, .. fields] else { return None }
  guard frame.lookup(name) is Some(Value(Some(ty))) else { return None }
  let mut current = ty
  for field in fields {
    match self.resolver.field_type(current, field~) {
      Some(next) => current = next
      None => return None
    }
  }
  Some(current)
}

///|
/// A resolved call: expanded if the callee is not on the path and the depth
/// allows.
fn Walker::call(
  self : Walker,
  def : @resolve.Definition,
  callee_text : String,
  span : @source.Span,
  frame : Frame,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
) -> Unit raise @graph.GraphError {
  let resolution : @graph.Resolution = match def.body {
    Extern => Unresolved(ExternStub(def.key))
    Code(_) =>
      if frame.stack.iter().any(k => k == def.key) {
        BackEdge(def.key)
      } else if frame.depth >= self.max_depth {
        DepthLimit(def.key)
      } else {
        Expanded(def.key)
      }
  }
  let node = self.add(
    parent,
    edge,
    Call(callee=callee_text, resolution~, target=def.target),
    span,
  )
  if resolution is Expanded(_) {
    let body = self.add(node, Call, Function(def.key), def.span)
    self.walk_body(def, body, frame.stack, frame.depth + 1)
  }
}

///|
fn Walker::walk_body(
  self : Walker,
  def : @resolve.Definition,
  node : @graph.NodeId,
  stack : @list.List[@graph.FnKey],
  depth : Int32,
) -> Unit raise @graph.GraphError {
  let frame : Frame = {
    def,
    scope: @list.List([]),
    stack: stack.prepend(def.key),
    depth,
  }
  match def.body {
    Code(body) => self.walk(body, frame.bind(def.params), node, Body)
    Extern => ()
  }
}

///|
/// Draws the decision graph of `entry` (`name` or `Type::name`) of the
/// package `package_path` (a full path), following resolved calls `depth`
/// levels below it.
pub fn draw(
  workspace : @resolve.Workspace,
  package_path~ : String,
  entry~ : String,
  depth~ : Int32,
) -> @graph.Graph raise DrawError {
  let resolver = @resolve.Resolver::new(workspace)
  let def = match resolver.function(home=package_path, name=entry) {
    Ok(def) => def
    Err(reason) => raise Entry(reason)
  }
  if def.body is Extern {
    raise ExternEntry(def.key)
  }
  let (builder, root) = @graph.GraphBuilder::new(
    module_name=resolver.module_name(),
    package_path~,
    entry~,
    depth~,
    root=def.key,
    span=def.span,
  )
  let walker : Walker = { resolver, builder, max_depth: depth, }
  walker.walk_body(def, root, @list.List([]), 0) catch {
    e => raise Build(e)
  }
  builder.finish()
}
