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
  /// The entry could not be resolved in its package. `candidates` are the
  /// package's methods `T::name` when no function is named as the entry
  /// (only a bare `name` can have them); none of them is chosen.
  Entry(@graph.Unresolved, candidates~ : Array[@graph.FnKey])
  /// The entry is an `extern` stub: it has no body to walk.
  ExternEntry(@graph.FnKey)
  /// The builder refused a node: a defect of the walk.
  Build(@graph.GraphError)
}

///|
pub impl Show for DrawError with fn output(self, logger) {
  match self {
    Entry(reason, candidates~) => {
      logger.write_string(reason.message())
      match candidates {
        [] => ()
        [one] => logger.write_string("; did you mean `\{one.name}`?")
        _ => {
          let names = candidates.map(c => "`\{c.name}`").join(", ")
          logger.write_string("; did you mean one of \{names}?")
        }
      }
    }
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
  /// The exact identities of the functions on the path from the root, this
  /// one included. A display key is not enough: an inherent method and a
  /// trait impl print the same `T::name` and are different functions.
  stack : @list.List[@resolve.ExactDefinitionKey]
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
      let node = match cond {
        Some(c) => {
          let node = self.add(parent, edge, For(cond=Some(c.text)), span)
          self.walk(c.expr, inner, node, Cond)
          node
        }
        None => self.add(parent, edge, For(cond=None), span)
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
    Return(value=Some(v), span~) => {
      let node = self.add(parent, edge, Return(value=Some(v.text)), span)
      self.walk(v.expr, frame, node, Return)
    }
    Return(value=None, span~) =>
      ignore(self.add(parent, edge, Return(value=None), span))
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
  let inner = frame.bind(arm.binders)
  let node = self.add(parent, edge, Arm(pattern=arm.pattern), arm.span)
  match arm.arm_guard {
    Some(g) => {
      let guard_node = self.add(node, Guard, ArmGuard(cond=g.text), g.span)
      self.walk(g.expr, inner, guard_node, Cond)
    }
    None => ()
  }
  self.walk(arm.body, inner, node, Body)
}

///|
/// The exit that a call of a name with no definition makes: `abort`,
/// `panic` and `fail`, the functions of `core` that leave the function.
fn exit_of(name : String, args : String) -> @graph.NodeKind? {
  match name {
    "abort" => Some(Abort(args~))
    "panic" => Some(Panic)
    "fail" => Some(Raise(value=args))
    _ => None
  }
}

///|
/// A call: the steps of its receiver or callee value, of its arguments, then
/// the call node. A name with no definition that is `abort`, `panic` or
/// `fail` is an exit instead, with the steps of its arguments under it.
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
  let home = frame.def.home
  let resolved : Result[@resolve.Definition, @graph.Resolution] = match callee {
    Name(name) =>
      match frame.lookup(name) {
        Some(_) => Err(Local(name~))
        None =>
          match self.resolver.function(home~, name~) {
            Ok(def) => Ok(def)
            Err(NoDefinition(..) as reason) =>
              match exit_of(name, args.map(a => a.text).join(", ")) {
                Some(kind) => {
                  let node = self.add(parent, edge, kind, span)
                  for a in args {
                    self.walk(a.expr, frame, node, Return)
                  }
                  return
                }
                None => Err(Unresolved(reason))
              }
            Err(reason) => Err(Unresolved(reason))
          }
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
    Ok(def) => self.call(def, callee_text, span, frame, parent, edge)
    // An ambiguous name may come from a file read for every target because
    // its condition is unknown: say so.
    Err(Unresolved(Ambiguous(definitions~, ..)) as resolution) =>
      ignore(
        self.add(
          parent,
          edge,
          Call(
            callee=callee_text,
            resolution~,
            target=self.target_of(definitions),
          ),
          span,
        ),
      )
    Err(resolution) =>
      ignore(
        self.add(
          parent,
          edge,
          Call(callee=callee_text, resolution~, target=Known),
          span,
        ),
      )
  }
}

///|
/// `Unknown` with the first definition whose file or item-level target
/// condition is not understood, else `Known`.
fn Walker::target_of(
  self : Walker,
  definitions : Array[(@graph.FnKey, @source.Span)],
) -> @graph.TargetChoice {
  for d in definitions {
    match self.resolver.definition_target(d.1) {
      Unknown(_) as unknown => return unknown
      Known => ()
    }
  }
  Known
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
/// A resolved call: expanded if the callee has a body, is not on the path
/// and the depth allows.
fn Walker::call(
  self : Walker,
  def : @resolve.Definition,
  callee_text : String,
  span : @source.Span,
  frame : Frame,
  parent : @graph.NodeId,
  edge : @graph.EdgeKind,
) -> Unit raise @graph.GraphError {
  let call = (resolution : @graph.Resolution) => {
    self.add(
      parent,
      edge,
      Call(callee=callee_text, resolution~, target=def.target),
      span,
    )
  }
  match def.body {
    Extern => ignore(call(Unresolved(ExternStub(def.key))))
    Code(body) => {
      if frame.stack.iter().any(k => k == def.exact()) {
        ignore(call(BackEdge(def.key)))
        return
      }
      if frame.depth >= self.max_depth {
        ignore(call(DepthLimit(def.key)))
        return
      }
      let node = call(Expanded(def.key))
      let function = self.add(node, Call, Function(def.key), def.span)
      self.walk_body(def, body, function, frame.stack, frame.depth + 1)
    }
  }
}

///|
/// Walks the body `body` of `def` under its `Function` node.
fn Walker::walk_body(
  self : Walker,
  def : @resolve.Definition,
  body : @syntax.Expr,
  node : @graph.NodeId,
  stack : @list.List[@resolve.ExactDefinitionKey],
  depth : Int32,
) -> Unit raise @graph.GraphError {
  let frame : Frame = {
    def,
    scope: @list.List([]),
    stack: stack.prepend(def.exact()),
    depth,
  }
  self.walk(body, frame.bind(def.params), node, Body)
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
  draw_with(@resolve.Resolver::new(workspace), package_path~, entry~, depth~)
}

///|
/// Draws with a resolver that already exists: its package cache is reused,
/// so drawing several entries of one workspace loads each package once.
/// The cache lives for one immutable source snapshot and target
/// configuration (the workspace the resolver was made from); a caller that
/// changes the source or target must make a new resolver. A package the
/// loader cannot read is cached as absent (a negative cache), so later
/// entries do not ask for it again.
pub fn draw_with(
  resolver : @resolve.Resolver,
  package_path~ : String,
  entry~ : String,
  depth~ : Int32,
) -> @graph.Graph raise DrawError {
  let def = match resolver.function(home=package_path, name=entry) {
    Ok(def) => def
    Err(reason) => {
      let candidates = match reason {
        NoDefinition(..) =>
          resolver.methods_named(home=package_path, method_name=entry)
        _ => []
      }
      raise Entry(reason, candidates~)
    }
  }
  draw_definition(resolver, def, package_path~, entry~, depth~)
}

///|
/// Draws the graph of a declaration already identified exactly: the root is
/// retrieved by its exact identity, never by name resolution, so an inherent
/// method cannot stand in for a selected trait implementation, an `extern`
/// stub for a selected body, or another declaration of the same name for the
/// selected one. Calls below the root are resolved exactly as `draw_with`
/// resolves them. Same cache rules as `draw_with`.
pub fn draw_exact(
  resolver : @resolve.Resolver,
  key : @resolve.ExactDefinitionKey,
  depth~ : Int32,
) -> @graph.Graph raise DrawError {
  let def = match resolver.exact(key) {
    Ok(def) => def
    Err(reason) => raise Entry(reason, candidates=[])
  }
  draw_definition(
    resolver,
    def,
    package_path=key.package_path,
    entry=def.key.name,
    depth~,
  )
}

///|
/// The one graph construction both entry points share.
fn draw_definition(
  resolver : @resolve.Resolver,
  def : @resolve.Definition,
  package_path~ : String,
  entry~ : String,
  depth~ : Int32,
) -> @graph.Graph raise DrawError {
  guard def.body is Code(body) else { raise ExternEntry(def.key) }
  let (builder, root) = @graph.GraphBuilder::new(
    module_name=resolver.module_name(),
    package_path~,
    entry~,
    depth~,
    target=resolver.target(),
    root=def.key,
    span=def.span,
  )
  let walker : Walker = { resolver, builder, max_depth: depth, }
  walker.walk_body(def, body, root, @list.List([]), 0) catch {
    e => raise Build(e)
  }
  builder.finish()
}
