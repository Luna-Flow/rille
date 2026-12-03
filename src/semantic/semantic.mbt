// Local semantic facts over the parser-free projection: lexical bindings,
// conservative reaching definitions, execution regions, and possible
// effects. This is not full MoonBit type inference and not general SSA.
//
// Unknown aliasing, captured state, unknown writes and unsupported calls
// invalidate value facts. At branch joins, reaching definitions are unioned,
// never picked. A loop body is analyzed once and joined with its entry state;
// `loop_conservative` records that fact.

///|
/// A function's identity in the semantic index.
#derive(Eq, Hash, Debug)
pub struct FunctionKey {
  declaration : @inventory.DeclarationId
}

///|
pub fn FunctionKey::from_declaration(
  declaration : @inventory.DeclarationId,
) -> FunctionKey {
  { declaration, }
}

///|
pub fn FunctionKey::declaration(self : FunctionKey) -> @inventory.DeclarationId {
  self.declaration
}

///|
pub fn FunctionKey::package_path(self : FunctionKey) -> String {
  self.declaration.package_path()
}

///|
pub fn FunctionKey::name(self : FunctionKey) -> String {
  self.declaration.display_name()
}

///|
pub fn FunctionKey::text(self : FunctionKey) -> String {
  self.declaration.reference()
}

///|
/// What a lexical binding is.
#derive(Eq, Debug)
pub(all) enum BindingKind {
  Parameter
  Local
  MutableLocal
  LoopBinder
  PatternBinder
}

///|
/// A lexical binding with its display name and declared type.
#derive(Debug)
pub struct Binding {
  id : @syntax.BindingId
  name : String
  written_type : @syntax.TypeName?
  mutable : Bool
  kind : BindingKind
  span : @source.Span
}

///|
pub fn Binding::id(self : Binding) -> @syntax.BindingId {
  self.id
}

///|
pub fn Binding::name(self : Binding) -> String {
  self.name
}

///|
pub fn Binding::written_type(self : Binding) -> @syntax.TypeName? {
  self.written_type
}

///|
pub fn Binding::mutable(self : Binding) -> Bool {
  self.mutable
}

///|
pub fn Binding::kind(self : Binding) -> BindingKind {
  self.kind
}

///|
/// The kind of a reaching definition.
#derive(Eq, Debug)
pub(all) enum DefinitionKind {
  Parameter
  Initial
  Assignment
  LoopEntry
  LoopJoin
}

///|
/// A reaching definition of a binding.
#derive(Debug)
pub struct Definition {
  id : Int32
  binding : @syntax.BindingId
  kind : DefinitionKind
  span : @source.Span
}

///|
pub fn Definition::id(self : Definition) -> Int32 {
  self.id
}

///|
pub fn Definition::binding(self : Definition) -> @syntax.BindingId {
  self.binding
}

///|
pub fn Definition::kind(self : Definition) -> DefinitionKind {
  self.kind
}

///|
/// Whether a binding's value at this point is stable: one reaching
/// definition, no assignment or loop join, and no invalidation.
#derive(Eq, Debug)
pub struct ValueFact {
  binding : @syntax.BindingId
  definitions : Array[Int32]
  stable : Bool
  reason : String
}

///|
pub fn ValueFact::binding(self : ValueFact) -> @syntax.BindingId {
  self.binding
}

///|
pub fn ValueFact::definitions(self : ValueFact) -> Array[Int32] {
  self.definitions.copy()
}

///|
pub fn ValueFact::stable(self : ValueFact) -> Bool {
  self.stable
}

///|
pub fn ValueFact::reason(self : ValueFact) -> String {
  self.reason
}

///|
/// The region kinds, classified independently of analyzability.
#derive(Eq, Hash, Debug)
pub(all) enum RegionKind {
  FunctionEntry
  ConditionalEvaluation
  ThenBranch
  ElseBranch
  LoopInitialization
  IterableEvaluation
  LoopCondition
  LoopBody
  LoopUpdate
  NormalLoopExit
  CallReceiver
  CallArgument
  ClosureBody
  Handler
}

///|
pub fn RegionKind::name(self : RegionKind) -> String {
  match self {
    FunctionEntry => "function_entry"
    ConditionalEvaluation => "conditional_evaluation"
    ThenBranch => "then_branch"
    ElseBranch => "else_branch"
    LoopInitialization => "loop_initialization"
    IterableEvaluation => "iterable_evaluation"
    LoopCondition => "loop_condition"
    LoopBody => "loop_body"
    LoopUpdate => "loop_update"
    NormalLoopExit => "normal_loop_exit"
    CallReceiver => "call_receiver"
    CallArgument => "call_argument"
    ClosureBody => "closure_body"
    Handler => "handler"
  }
}

///|
/// One execution region.
#derive(Debug)
pub struct Region {
  id : Int32
  kind : RegionKind
  span : @source.Span
  parent : Int32?
}

///|
pub fn Region::id(self : Region) -> Int32 {
  self.id
}

///|
pub fn Region::kind(self : Region) -> RegionKind {
  self.kind
}

///|
pub fn Region::span(self : Region) -> @source.Span {
  self.span
}

///|
pub fn Region::parent(self : Region) -> Int32? {
  self.parent
}

///|
/// A possible-effects summary with explicit reasons.
#derive(Debug)
pub struct EffectSummary {
  effect : @flow.Effect
  reasons : Array[String]
}

///|
pub fn EffectSummary::empty() -> EffectSummary {
  { effect: @flow.Effect::empty(), reasons: [], }
}

///|
pub fn EffectSummary::unknown(reason : String) -> EffectSummary {
  { effect: @flow.Effect::unknown(), reasons: [reason], }
}

///|
pub fn EffectSummary::effect(self : EffectSummary) -> @flow.Effect {
  self.effect
}

///|
pub fn EffectSummary::reasons(self : EffectSummary) -> Array[String] {
  self.reasons.copy()
}

///|
fn join_effect(a : EffectSummary, b : EffectSummary) -> EffectSummary {
  let reasons = a.reasons.copy()
  for reason in b.reasons {
    if !reasons.contains(reason) {
      reasons.push(reason)
    }
  }
  { effect: a.effect.join(b.effect), reasons, }
}

///|
fn with_effect(
  a : EffectSummary,
  kind : @flow.EffectKind,
  reason : String,
) -> EffectSummary {
  let reasons = a.reasons.copy()
  if !reasons.contains(reason) {
    reasons.push(reason)
  }
  { effect: a.effect.join(@flow.Effect::singleton(kind)), reasons, }
}

///|
/// One fact about the path that reaches a condition: a condition that was
/// already decided, and whether it held on this path. The path of a condition
/// is the conjunction of its facts, which is what the condition may assume
/// when it is evaluated.
#derive(Eq, Debug)
pub struct PathFact {
  condition : Int32
  positive : Bool
}

///|
pub fn PathFact::condition(self : PathFact) -> Int32 {
  self.condition
}

///|
/// `true` when the condition held on this path, `false` when it did not.
pub fn PathFact::positive(self : PathFact) -> Bool {
  self.positive
}

///|
/// A condition fact: its text, the bindings it mentions, their reaching
/// definitions and stability, its region, and a Boolean formula when the
/// subset supports one.
#derive(Debug)
pub struct ConditionFact {
  index : Int32
  text : String
  span : @source.Span
  region : Int32
  formula : @reason.Formula?
  atoms : Array[String]
  bindings : Array[ValueFact]
  unsupported : Array[String]
  /// The enclosing branch decisions, outermost first. Empty for a condition
  /// that every path reaches.
  path : Array[PathFact]
}

///|
pub fn ConditionFact::index(self : ConditionFact) -> Int32 {
  self.index
}

///|
pub fn ConditionFact::text(self : ConditionFact) -> String {
  self.text
}

///|
pub fn ConditionFact::span(self : ConditionFact) -> @source.Span {
  self.span
}

///|
pub fn ConditionFact::region(self : ConditionFact) -> Int32 {
  self.region
}

///|
pub fn ConditionFact::formula(self : ConditionFact) -> @reason.Formula? {
  self.formula
}

///|
pub fn ConditionFact::atoms(self : ConditionFact) -> Array[String] {
  self.atoms.copy()
}

///|
pub fn ConditionFact::bindings(self : ConditionFact) -> Array[ValueFact] {
  self.bindings.copy()
}

///|
pub fn ConditionFact::unsupported(self : ConditionFact) -> Array[String] {
  self.unsupported.copy()
}

///|
/// The branch decisions that reach this condition, outermost first.
pub fn ConditionFact::path(self : ConditionFact) -> Array[PathFact] {
  self.path.copy()
}

///|
/// A semantic diagnostic: unsupported syntax, an unknown write, a captured
/// state, or an exhausted domain.
#derive(Eq, Debug)
pub struct SemanticDiagnostic {
  kind : String
  span : @source.Span
  message : String
}

///|
pub fn SemanticDiagnostic::new(
  kind~ : String,
  span~ : @source.Span,
  message~ : String,
) -> SemanticDiagnostic {
  { kind, span, message, }
}

///|
pub fn SemanticDiagnostic::kind(self : SemanticDiagnostic) -> String {
  self.kind
}

///|
pub fn SemanticDiagnostic::message(self : SemanticDiagnostic) -> String {
  self.message
}

///|
/// A function's semantic model.
#derive(Debug)
pub struct SemanticModel {
  key : FunctionKey
  file : String
  params : Array[Binding]
  bindings : Array[Binding]
  definitions : Array[Definition]
  conditions : Array[ConditionFact]
  regions : Array[Region]
  region_effects : Array[RegionEffect]
  effect : EffectSummary
  bool_domain : Array[Binding]
  domain_model : @reason.Model?
  diagnostics : Array[SemanticDiagnostic]
  loop_conservative : Bool
}

///|
pub fn SemanticModel::key(self : SemanticModel) -> FunctionKey {
  self.key
}

///|
pub fn SemanticModel::file(self : SemanticModel) -> String {
  self.file
}

///|
pub fn SemanticModel::params(self : SemanticModel) -> Array[Binding] {
  self.params.copy()
}

///|
pub fn SemanticModel::bindings(self : SemanticModel) -> Array[Binding] {
  self.bindings.copy()
}

///|
pub fn SemanticModel::conditions(self : SemanticModel) -> Array[ConditionFact] {
  self.conditions.copy()
}

///|
pub fn SemanticModel::regions(self : SemanticModel) -> Array[Region] {
  self.regions.copy()
}

///|
pub fn SemanticModel::effect(self : SemanticModel) -> EffectSummary {
  self.effect
}

///|
pub fn SemanticModel::bool_domain(self : SemanticModel) -> Array[Binding] {
  self.bool_domain.copy()
}

///|
pub fn SemanticModel::domain_model(self : SemanticModel) -> @reason.Model? {
  self.domain_model
}

///|
pub fn SemanticModel::diagnostics(
  self : SemanticModel,
) -> Array[SemanticDiagnostic] {
  self.diagnostics.copy()
}

///|
pub fn SemanticModel::loop_conservative(self : SemanticModel) -> Bool {
  self.loop_conservative
}

///|
/// A raw function definition retained by the index.
#derive(Debug)
struct RawFunction {
  key : FunctionKey
  file : String
  function : @syntax.SemFunction
}

///|
/// The semantic index: raw functions by key, models computed on demand and
/// cached. It also owns the source snapshot and target its models belong to.
pub struct SemanticIndex {
  priv raw : Map[FunctionKey, RawFunction]
  priv models : Map[FunctionKey, SemanticModel?]
  priv snapshot_id : String
  priv target : String
}

///|
fn find_source_file(
  pkg : @inventory.RepositoryPackage,
  target : String,
  path : String,
) -> @source.SourceFile? {
  for file in pkg.resolver_files(target) {
    if file.path == path {
      return Some(file)
    }
  }
  None
}

///|
/// Builds an index for the requested keys only. Files are parsed once even
/// when they contain several requested functions; files with no requested
/// function are not parsed.
pub fn SemanticIndex::build(
  repository : @inventory.Repository,
  declarations : Array[@inventory.Declaration],
  snapshot_id~ : String,
) -> SemanticIndex {
  let parsed_files : Map[String, @syntax.ParsedSemanticFile] = Map([])
  let raw : Map[FunctionKey, RawFunction] = Map([])
  for declaration in declarations {
    let id = declaration.id()
    let path = id.file()
    let parsed = match parsed_files.get(path) {
      Some(parsed) => parsed
      None =>
        match repository.find_package(id.package_path()) {
          Some(pkg) =>
            match find_source_file(pkg, repository.target, path) {
              Some(file) => {
                let parsed = @syntax.parse_semantic(file)
                parsed_files[path] = parsed
                parsed
              }
              None => continue
            }
          None => continue
        }
    }
    let mut matched : @syntax.SemFunction? = None
    for function in parsed.functions {
      let owner_matches = match (id.kind(), function.owner) {
        (Free, Free) => true
        (Inherent, Inherent(t)) => id.owner() == t.name
        (TraitImpl, TraitImpl(t)) => id.owner() == t.name
        _ => false
      }
      if owner_matches && function.name == id.name() {
        matched = Some(function)
      }
    }
    match matched {
      Some(function) => {
        let key = FunctionKey::from_declaration(id)
        raw[key] = { key, file: path, function, }
      }
      None => ()
    }
  }
  { raw, models: Map([]), snapshot_id, target: repository.target, }
}

///|
/// The function keys present in the index.
pub fn SemanticIndex::keys(self : SemanticIndex) -> Array[FunctionKey] {
  let out = []
  for key, _ in self.raw {
    out.push(key)
  }
  out.sort_by((a, b) => a.text().compare(b.text()))
  out
}

///|
pub fn SemanticIndex::model(
  self : SemanticIndex,
  key : FunctionKey,
) -> SemanticModel? {
  match self.models.get(key) {
    Some(cached) => cached
    None => {
      let model = match self.raw.get(key) {
        Some(raw) => Some(analyze(raw, self.snapshot_id, self.target))
        None => None
      }
      self.models[key] = model
      model
    }
  }
}

///|
/// The mutable analysis state.
priv struct State {
  values : Map[@syntax.BindingId, Array[Int32]]
  invalidated : Map[@syntax.BindingId, String]
}

///|
fn state_copy(state : State) -> State {
  let values : Map[@syntax.BindingId, Array[Int32]] = Map([])
  for binding, defs in state.values {
    values[binding] = defs.copy()
  }
  let invalidated : Map[@syntax.BindingId, String] = Map([])
  for binding, reason in state.invalidated {
    invalidated[binding] = reason
  }
  { values, invalidated, }
}

///|
fn state_join(a : State, b : State) -> State {
  let values : Map[@syntax.BindingId, Array[Int32]] = Map([])
  for binding, defs in a.values {
    values[binding] = defs.copy()
  }
  for binding, defs in b.values {
    match values.get(binding) {
      Some(existing) => {
        let merged = existing.copy()
        for def in defs {
          if !merged.contains(def) {
            merged.push(def)
          }
        }
        values[binding] = merged
      }
      None => values[binding] = defs.copy()
    }
  }
  let invalidated : Map[@syntax.BindingId, String] = Map([])
  for binding, reason in a.invalidated {
    invalidated[binding] = reason
  }
  for binding, reason in b.invalidated {
    if !invalidated.contains(binding) {
      invalidated[binding] = reason
    }
  }
  { values, invalidated, }
}

///|
priv struct Analyzer {
  mut next_definition : Int32
  mut next_region : Int32
  mut next_condition : Int32
  mut loop_conservative : Bool
  bindings : Map[@syntax.BindingId, Binding]
  definitions : Array[Definition]
  conditions : Array[ConditionFact]
  regions : Array[Region]
  region_effects : Array[RegionEffect]
  diagnostics : Array[SemanticDiagnostic]
  /// The defining expression of an immutable local Bool binding. A condition
  /// that mentions the binding is analyzed through its definition, because the
  /// alias and the expression it names can only be compared through it.
  substitutions : Map[@syntax.BindingId, @syntax.SemExpr]
  /// The branch decisions currently enclosing the walk, outermost first.
  path : Array[PathFact]
}

///|

///|

///|
fn Analyzer::add_definition(
  self : Analyzer,
  binding : @syntax.BindingId,
  kind : DefinitionKind,
  span : @source.Span,
) -> Int32 {
  let id = self.next_definition
  self.next_definition += 1
  self.definitions.push({ id, binding, kind, span, })
  id
}

///|
fn Analyzer::region(
  self : Analyzer,
  kind : RegionKind,
  span : @source.Span,
  parent : Int32?,
) -> Int32 {
  let id = self.next_region
  self.next_region += 1
  self.regions.push({ id, kind, span, parent, })
  id
}

///|
fn Analyzer::diagnose(
  self : Analyzer,
  kind : String,
  span : @source.Span,
  message : String,
) -> Unit {
  self.diagnostics.push(SemanticDiagnostic::new(kind~, span~, message~))
}

///|
fn invalidate_mutable(
  analyzer : Analyzer,
  state : State,
  reason : String,
) -> Unit {
  for binding, info in analyzer.bindings {
    if info.mutable {
      state.invalidated[binding] = reason
    }
  }
}

///|
/// Records the definition of a single immutable local, so a later condition
/// that names the local is analyzed through the expression it was defined by.
/// A mutable local is never recorded: it can change between the two uses, and a
/// substituted formula would hide that. A multi-binder `let` is skipped because
/// one value cannot stand for several binders.
fn record_substitution(
  analyzer : Analyzer,
  binders : Array[@syntax.SemBinder],
  value : @syntax.SemExpr,
) -> Unit {
  match binders {
    [binder] => if !binder.mutable { analyzer.substitutions[binder.id] = value }
    _ => ()
  }
}

///|
/// Adds the initial definitions of `binders` to the state.
fn bind_definitions(
  analyzer : Analyzer,
  state : State,
  binders : Array[@syntax.SemBinder],
  kind : DefinitionKind,
) -> Unit {
  for binder in binders {
    let def = analyzer.add_definition(binder.id, kind, binder.span)
    state.values[binder.id] = [def]
  }
}

///|
fn collect_binding(
  analyzer : Analyzer,
  binder : @syntax.SemBinder,
  kind : BindingKind,
) -> Unit {
  analyzer.bindings[binder.id] = {
    id: binder.id,
    name: binder.name,
    written_type: binder.written_type,
    mutable: binder.mutable,
    kind,
    span: binder.span,
  }
}

///|
/// Collects every lexical binding before analysis, so an assignment can be
/// classified even when it appears before its binder in source order.
fn collect_bindings(analyzer : Analyzer, expr : @syntax.SemExpr) -> Unit {
  match expr {
    Let(bindings~, value~, body~, ..) => {
      collect_bindings(analyzer, value)
      for binder in bindings {
        collect_binding(
          analyzer,
          binder,
          if binder.mutable {
            MutableLocal
          } else {
            Local
          },
        )
      }
      collect_bindings(analyzer, body)
    }
    Guard(binders~, cond~, otherwise~, rest~, ..) => {
      collect_bindings(analyzer, cond)
      for binder in binders {
        collect_binding(analyzer, binder, PatternBinder)
      }
      match otherwise {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
      collect_bindings(analyzer, rest)
    }
    While(cond~, body~, else_~, ..) => {
      collect_bindings(analyzer, cond)
      collect_bindings(analyzer, body)
      match else_ {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
    }
    For(init~, cond~, update~, body~, else_~, ..) => {
      for pair in init {
        collect_bindings(analyzer, pair.1)
        collect_binding(analyzer, pair.0, LoopBinder)
      }
      match cond {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
      for x in update {
        collect_bindings(analyzer, x)
      }
      collect_bindings(analyzer, body)
      match else_ {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
    }
    ForIn(binders~, iterable~, body~, else_~, ..) => {
      collect_bindings(analyzer, iterable)
      for binder in binders {
        collect_binding(analyzer, binder, LoopBinder)
      }
      collect_bindings(analyzer, body)
      match else_ {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
    }
    If(cond~, then_~, else_~, ..) => {
      collect_bindings(analyzer, cond)
      collect_bindings(analyzer, then_)
      match else_ {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
    }
    Seq(items~, ..) =>
      for item in items {
        collect_bindings(analyzer, item)
      }
    And(lhs~, rhs~, ..) | Or(lhs~, rhs~, ..) => {
      collect_bindings(analyzer, lhs)
      collect_bindings(analyzer, rhs)
    }
    Not(value~, ..) => collect_bindings(analyzer, value)
    Call(receiver~, args~, ..) => {
      match receiver {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
      for arg in args {
        collect_bindings(analyzer, arg)
      }
    }
    Opaque(parts~, ..) | Unsupported(parts~, ..) =>
      for part in parts {
        collect_bindings(analyzer, part)
      }
    Return(value~, ..) =>
      match value {
        Some(x) => collect_bindings(analyzer, x)
        None => ()
      }
    Raise(value~, ..) => collect_bindings(analyzer, value)
    _ => ()
  }
}

///|
/// The bindings a condition mentions, in first-appearance order.
fn used_bindings(expr : @syntax.SemExpr) -> Array[@syntax.BindingId] {
  let out : Array[@syntax.BindingId] = []
  fn visit(e : @syntax.SemExpr) -> Unit {
    match e {
      Var(binding=Some(id), ..) => if !out.contains(id) { out.push(id) }
      Let(value~, body~, ..) => {
        visit(value)
        visit(body)
      }
      Assign(value~, ..) => visit(value)
      Seq(items~, ..)
      | Opaque(parts=items, ..)
      | Unsupported(parts=items, ..) =>
        for item in items {
          visit(item)
        }
      If(cond~, then_~, else_~, ..) => {
        visit(cond)
        visit(then_)
        match else_ {
          Some(x) => visit(x)
          None => ()
        }
      }
      Guard(cond~, otherwise~, rest~, ..) => {
        visit(cond)
        match otherwise {
          Some(x) => visit(x)
          None => ()
        }
        visit(rest)
      }
      While(cond~, body~, else_~, ..) => {
        visit(cond)
        visit(body)
        match else_ {
          Some(x) => visit(x)
          None => ()
        }
      }
      For(init~, cond~, update~, body~, else_~, ..) => {
        for pair in init {
          visit(pair.1)
        }
        match cond {
          Some(x) => visit(x)
          None => ()
        }
        for x in update {
          visit(x)
        }
        visit(body)
        match else_ {
          Some(x) => visit(x)
          None => ()
        }
      }
      ForIn(binders~, iterable~, body~, else_~, ..) => {
        ignore(binders)
        visit(iterable)
        visit(body)
        match else_ {
          Some(x) => visit(x)
          None => ()
        }
      }
      Return(value~, ..) =>
        match value {
          Some(x) => visit(x)
          None => ()
        }
      Raise(value~, ..) => visit(value)
      And(lhs~, rhs~, ..) | Or(lhs~, rhs~, ..) => {
        visit(lhs)
        visit(rhs)
      }
      Not(value~, ..) => visit(value)
      Call(receiver~, args~, ..) => {
        match receiver {
          Some(x) => visit(x)
          None => ()
        }
        for arg in args {
          visit(arg)
        }
      }
      _ => ()
    }
  }
  visit(expr)
  out
}

///|
fn value_fact(
  analyzer : Analyzer,
  state : State,
  id : @syntax.BindingId,
) -> ValueFact {
  let defs = state.values.get(id).unwrap_or([]).copy()
  let invalid = state.invalidated.get(id)
  let stable = match invalid {
    Some(_) => false
    None =>
      defs.length() == 1 &&
      analyzer.definitions
      .iter()
      .any(d => d.id == defs[0] && (d.kind is Initial || d.kind is Parameter))
  }
  let reason = match invalid {
    Some(reason) => reason
    None =>
      if defs.length() == 0 {
        "no reaching definition"
      } else if defs.length() > 1 {
        "multiple reaching definitions at a join"
      } else if stable {
        "one initial reaching definition"
      } else {
        "a reaching definition is an assignment or a loop join"
      }
  }
  { binding: id, definitions: defs, stable, reason, }
}

///|
/// The Boolean formula of an expression, only for the supported subset:
/// Bool literals, immutable Bool parameters, `!`, `&&` and `||`, and an
/// immutable local Bool alias whose definition is in the subset. The alias is
/// substituted, so two conditions can be compared through the definitions they
/// name instead of stopping at the alias name.
fn formula_of(
  model : @reason.Model?,
  binding_vars : Map[@syntax.BindingId, @reason.VarId],
  substitutions : Map[@syntax.BindingId, @syntax.SemExpr],
  expr : @syntax.SemExpr,
) -> (@reason.Formula?, Array[String]) {
  match model {
    None => (None, ["no finite Boolean model"])
    Some(_) => {
      let unsupported : Array[String] = []
      // One shared remaining budget, decremented by every visited node, so an
      // oversized formula is refused before a larger one is built.
      let budget : Array[Int32] = [formula_node_limit]
      fn convert(
        e : @syntax.SemExpr,
        binding_vars : Map[@syntax.BindingId, @reason.VarId],
        substitutions : Map[@syntax.BindingId, @syntax.SemExpr],
        unsupported : Array[String],
        depth : Int32,
        budget : Array[Int32],
      ) -> @reason.Formula? {
        // Every visited node costs one unit before it is converted, so the
        // bound holds even for a wide expression with no aliases.
        budget[0] = budget[0] - 1
        if budget[0] < 0 {
          unsupported.push(
            "the condition formula exceeds \{formula_node_limit} nodes",
          )
          return None
        }
        match e {
          BoolLit(value~, ..) => Some(@reason.Formula::from_bool(value))
          Var(binding=Some(id), name~, ..) =>
            match binding_vars.get(id) {
              Some(variable) => Some(@reason.Formula::atom(variable))
              None =>
                match substitutions.get(id) {
                  Some(definition) =>
                    if depth >= substitution_depth {
                      unsupported.push(
                        "the local Bool alias `\{name}` nests deeper than \{substitution_depth} definitions",
                      )
                      None
                    } else {
                      convert(
                        definition,
                        binding_vars,
                        substitutions,
                        unsupported,
                        depth + 1,
                        budget,
                      )
                    }
                  None => {
                    unsupported.push("variable \{name} is not a Bool parameter")
                    None
                  }
                }
            }
          Var(binding=None, name~, ..) => {
            unsupported.push("free name \{name} is not a Bool parameter")
            None
          }
          Not(value~, ..) =>
            match
              convert(
                value, binding_vars, substitutions, unsupported, depth, budget,
              ) {
              Some(inner) => Some(Not(inner))
              None => None
            }
          And(lhs~, rhs~, ..) =>
            match
              (
                convert(
                  lhs, binding_vars, substitutions, unsupported, depth, budget,
                ),
                convert(
                  rhs, binding_vars, substitutions, unsupported, depth, budget,
                ),
              ) {
              (Some(a), Some(b)) => Some(And(a, b))
              _ => None
            }
          Or(lhs~, rhs~, ..) =>
            match
              (
                convert(
                  lhs, binding_vars, substitutions, unsupported, depth, budget,
                ),
                convert(
                  rhs, binding_vars, substitutions, unsupported, depth, budget,
                ),
              ) {
              (Some(a), Some(b)) => Some(Or(a, b))
              _ => None
            }
          Opaque(text~, ..) => {
            unsupported.push("opaque predicate `\{text}`")
            None
          }
          Unsupported(kind~, ..) => {
            unsupported.push("unsupported \{kind}")
            None
          }
          Call(callee~, ..) => {
            unsupported.push("call `\{callee}` is not a Bool connective")
            None
          }
          _ => {
            unsupported.push("expression is not in the Boolean subset")
            None
          }
        }
      }
      let formula = convert(
        expr, binding_vars, substitutions, unsupported, 0, budget,
      )
      let atoms = match formula {
        Some(f) => f.atoms().map(v => v.name)
        None => []
      }
      (formula, merge_unsupported(unsupported, atoms))
    }
  }
}

///|
fn merge_unsupported(
  unsupported : Array[String],
  atoms : Array[String],
) -> Array[String] {
  ignore(atoms)
  unsupported
}

///|
/// The bindings a condition really depends on: the ones it names, plus the ones
/// named by the definition of every local Bool alias it names. A substituted
/// alias must not hide an unstable parameter behind a stable local.
fn resolved_bindings(
  expr : @syntax.SemExpr,
  substitutions : Map[@syntax.BindingId, @syntax.SemExpr],
) -> Array[@syntax.BindingId] {
  let out = used_bindings(expr)
  let mut next = 0
  let mut depth = 0
  while next < out.length() && depth <= substitution_depth {
    let length_before = out.length()
    for id in out[next:length_before] {
      match substitutions.get(id) {
        Some(definition) =>
          for inner in used_bindings(definition) {
            if !out.contains(inner) {
              out.push(inner)
            }
          }
        None => ()
      }
    }
    next = length_before
    depth += 1
  }
  out
}

///|
/// Records a condition and analyzes its evaluation.
fn analyze_condition(
  analyzer : Analyzer,
  expr : @syntax.SemExpr,
  text : String,
  span : @source.Span,
  region : Int32,
  state : State,
  binding_vars : Map[@syntax.BindingId, @reason.VarId],
  model : @reason.Model?,
) -> Unit {
  let before = state_copy(state)
  let used = resolved_bindings(expr, analyzer.substitutions)
  let facts = used.map(id => value_fact(analyzer, before, id))
  let (formula, unsupported) = formula_of(
    model,
    binding_vars,
    analyzer.substitutions,
    expr,
  )
  let atoms = match formula {
    Some(f) => f.atoms().map(v => v.name)
    None => []
  }
  analyzer.conditions.push({
    index: analyzer.next_condition,
    text,
    span,
    region,
    formula,
    atoms,
    bindings: facts,
    unsupported,
    path: analyzer.path.copy(),
  })
  analyzer.next_condition += 1
}

///|
/// Analyzes one expression in evaluation order.
fn analyze_expr(
  analyzer : Analyzer,
  expr : @syntax.SemExpr,
  state : State,
  binding_vars : Map[@syntax.BindingId, @reason.VarId],
  model : @reason.Model?,
) -> State {
  match expr {
    BoolLit(..) | Unit(_) | Var(..) | Closure(..) => state
    Let(bindings~, value~, body~, ..) => {
      let after_value = analyze_expr(
        analyzer, value, state, binding_vars, model,
      )
      bind_definitions(analyzer, after_value, bindings, Initial)
      record_substitution(analyzer, bindings, value)
      analyze_expr(analyzer, body, after_value, binding_vars, model)
    }
    Assign(binding~, name~, value~, augmented~, span~) => {
      let after_value = analyze_expr(
        analyzer, value, state, binding_vars, model,
      )
      match binding {
        Some(id) => {
          let kind = if augmented { LoopJoin } else { Assignment }
          let def = analyzer.add_definition(id, kind, span)
          after_value.values[id] = [def]
          ignore(after_value.invalidated.remove(id))
        }
        None => {
          analyzer.diagnose(
            "unknown_write",
            span,
            "assignment to `\{name}` has no lexical binding",
          )
          invalidate_mutable(
            analyzer, after_value, "an unknown write may alias it",
          )
        }
      }
      after_value
    }
    Seq(items~, ..) => {
      let mut current = state
      for item in items {
        current = analyze_expr(analyzer, item, current, binding_vars, model)
      }
      current
    }
    If(cond~, cond_text~, then_~, else_~, span~) => {
      let cond_region = analyzer.region(ConditionalEvaluation, span, Some(0))
      analyze_condition(
        analyzer, cond, cond_text, span, cond_region, state, binding_vars, model,
      )
      // The decision is known after the condition was recorded, so the branches
      // can assume it.
      let decided = analyzer.next_condition - 1
      let after_cond = analyze_expr(
        analyzer,
        cond,
        state_copy(state),
        binding_vars,
        model,
      )
      analyzer.path.push({ condition: decided, positive: true, })
      let then_state = analyze_expr(
        analyzer,
        then_,
        state_copy(after_cond),
        binding_vars,
        model,
      )
      ignore(analyzer.path.pop())
      record_effect(analyzer, "if_then", span, then_)
      match else_ {
        Some(x) => record_effect(analyzer, "if_else", span, x)
        None => ()
      }
      let else_state = match else_ {
        Some(x) => {
          analyzer.path.push({ condition: decided, positive: false, })
          let result = analyze_expr(
            analyzer,
            x,
            state_copy(after_cond),
            binding_vars,
            model,
          )
          ignore(analyzer.path.pop())
          result
        }
        None => state_copy(after_cond)
      }
      state_join(then_state, else_state)
    }
    Guard(cond~, cond_text~, binders~, otherwise~, rest~, span~) => {
      let region = analyzer.region(ConditionalEvaluation, span, Some(0))
      analyze_condition(
        analyzer, cond, cond_text, span, region, state, binding_vars, model,
      )
      let after_cond = analyze_expr(
        analyzer,
        cond,
        state_copy(state),
        binding_vars,
        model,
      )
      let decided = analyzer.next_condition - 1
      let otherwise_state = match otherwise {
        Some(x) => {
          analyzer.path.push({ condition: decided, positive: false, })
          let result = analyze_expr(
            analyzer,
            x,
            state_copy(after_cond),
            binding_vars,
            model,
          )
          ignore(analyzer.path.pop())
          result
        }
        None => state_copy(after_cond)
      }
      let rest_state = state_copy(after_cond)
      bind_definitions(analyzer, rest_state, binders, Initial)
      analyzer.path.push({ condition: decided, positive: true, })
      let rest_state = analyze_expr(
        analyzer, rest, rest_state, binding_vars, model,
      )
      ignore(analyzer.path.pop())
      state_join(otherwise_state, rest_state)
    }
    While(cond~, cond_text~, body~, else_~, span~) => {
      analyzer.loop_conservative = true
      let cond_region = analyzer.region(LoopCondition, span, Some(0))
      analyze_condition(
        analyzer, cond, cond_text, span, cond_region, state, binding_vars, model,
      )
      let after_cond = analyze_expr(
        analyzer,
        cond,
        state_copy(state),
        binding_vars,
        model,
      )
      let decided = analyzer.next_condition - 1
      ignore(analyzer.region(LoopBody, span, Some(0)))
      record_effect(analyzer, "loop_body", span, body)
      analyzer.path.push({ condition: decided, positive: true, })
      let body_state = analyze_expr(
        analyzer,
        body,
        state_copy(after_cond),
        binding_vars,
        model,
      )
      ignore(analyzer.path.pop())
      let joined = state_join(after_cond, body_state)
      match else_ {
        Some(x) => {
          let exit_region = analyzer.region(NormalLoopExit, span, Some(0))
          ignore(exit_region)
          analyzer.path.push({ condition: decided, positive: false, })
          let result = analyze_expr(analyzer, x, joined, binding_vars, model)
          ignore(analyzer.path.pop())
          result
        }
        None => joined
      }
    }
    For(init~, cond~, cond_text~, update~, body~, else_~, span~) => {
      analyzer.loop_conservative = true
      ignore(analyzer.region(LoopInitialization, span, Some(0)))
      let mut current = state
      for pair in init {
        current = analyze_expr(analyzer, pair.1, current, binding_vars, model)
        let def = analyzer.add_definition(pair.0.id, LoopEntry, pair.0.span)
        current.values[pair.0.id] = [def]
      }
      let cond_region = analyzer.region(LoopCondition, span, Some(0))
      match cond {
        Some(c) =>
          analyze_condition(
            analyzer, c, cond_text, span, cond_region, current, binding_vars, model,
          )
        None => ()
      }
      let decided : Int32? = match cond {
        Some(_) => Some(analyzer.next_condition - 1)
        None => None
      }
      let after_cond = match cond {
        Some(c) =>
          analyze_expr(analyzer, c, state_copy(current), binding_vars, model)
        None => current
      }
      ignore(analyzer.region(LoopBody, span, Some(0)))
      record_effect(analyzer, "loop_body", span, body)
      match decided {
        Some(index) => analyzer.path.push({ condition: index, positive: true, })
        None => ()
      }
      let body_state = analyze_expr(
        analyzer,
        body,
        state_copy(after_cond),
        binding_vars,
        model,
      )
      match decided {
        Some(_) => ignore(analyzer.path.pop())
        None => ()
      }
      ignore(analyzer.region(LoopUpdate, span, Some(0)))
      let mut updated = body_state
      for u in update {
        updated = analyze_expr(analyzer, u, updated, binding_vars, model)
      }
      let joined = state_join(after_cond, updated)
      match else_ {
        Some(x) => {
          ignore(analyzer.region(NormalLoopExit, span, Some(0)))
          match decided {
            Some(index) =>
              analyzer.path.push({ condition: index, positive: false, })
            None => ()
          }
          let result = analyze_expr(analyzer, x, joined, binding_vars, model)
          match decided {
            Some(_) => ignore(analyzer.path.pop())
            None => ()
          }
          result
        }
        None => joined
      }
    }
    ForIn(binders~, iterable~, body~, else_~, span~, ..) => {
      analyzer.loop_conservative = true
      ignore(analyzer.region(IterableEvaluation, span, Some(0)))
      let after_iter = analyze_expr(
        analyzer,
        iterable,
        state_copy(state),
        binding_vars,
        model,
      )
      let body_state = state_copy(after_iter)
      bind_definitions(analyzer, body_state, binders, LoopEntry)
      ignore(analyzer.region(LoopBody, span, Some(0)))
      record_effect(analyzer, "loop_body", span, body)
      let body_state = analyze_expr(
        analyzer, body, body_state, binding_vars, model,
      )
      let joined = state_join(after_iter, body_state)
      match else_ {
        Some(x) => {
          ignore(analyzer.region(NormalLoopExit, span, Some(0)))
          analyze_expr(analyzer, x, joined, binding_vars, model)
        }
        None => joined
      }
    }
    Return(value~, ..) =>
      match value {
        Some(x) => analyze_expr(analyzer, x, state, binding_vars, model)
        None => state
      }
    Raise(value~, ..) =>
      analyze_expr(analyzer, value, state, binding_vars, model)
    And(lhs~, rhs~, ..) | Or(lhs~, rhs~, ..) => {
      let after_lhs = analyze_expr(analyzer, lhs, state, binding_vars, model)
      analyze_expr(analyzer, rhs, after_lhs, binding_vars, model)
    }
    Not(value~, ..) => analyze_expr(analyzer, value, state, binding_vars, model)
    Call(receiver~, args~, ..) => {
      let mut current = state
      match receiver {
        Some(x) => {
          ignore(analyzer.region(CallReceiver, x.span(), Some(0)))
          current = analyze_expr(analyzer, x, current, binding_vars, model)
        }
        None => ()
      }
      for arg in args {
        ignore(analyzer.region(CallArgument, arg.span(), Some(0)))
        current = analyze_expr(analyzer, arg, current, binding_vars, model)
      }
      invalidate_mutable(
        analyzer, current, "an unknown call may write through aliases",
      )
      current
    }
    Opaque(kind~, parts~, ..) => {
      let mut current = state
      for part in parts {
        current = analyze_expr(analyzer, part, current, binding_vars, model)
      }
      if kind == "array_set" {
        invalidate_mutable(
          analyzer, current, "an array write may alias a binding",
        )
      }
      current
    }
    Unsupported(kind~, span~, parts~, ..) => {
      analyzer.diagnose(
        "unsupported",
        span,
        "unsupported construct `\{kind}`; its value facts are unknown",
      )
      let mut current = state
      for part in parts {
        current = analyze_expr(analyzer, part, current, binding_vars, model)
      }
      invalidate_mutable(
        analyzer, current, "an unsupported construct may write through aliases",
      )
      current
    }
  }
}

///|
/// The possible effects of an expression. A call is unknown, never assumed
/// pure because no call is visible.
fn effect_of(analyzer : Analyzer, expr : @syntax.SemExpr) -> EffectSummary {
  match expr {
    BoolLit(..) | Unit(_) | Var(..) => EffectSummary::empty()
    Let(value~, body~, ..) =>
      join_effect(effect_of(analyzer, value), effect_of(analyzer, body))
    Assign(binding~, value~, ..) => {
      let inner = effect_of(analyzer, value)
      match binding {
        Some(_) => inner
        None => EffectSummary::unknown("assignment to an unknown target")
      }
    }
    Seq(items~, ..) => {
      let mut current = EffectSummary::empty()
      for item in items {
        current = join_effect(current, effect_of(analyzer, item))
      }
      current
    }
    If(cond~, then_~, else_~, ..) => {
      let mut current = join_effect(
        effect_of(analyzer, cond),
        effect_of(analyzer, then_),
      )
      match else_ {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      current
    }
    Guard(cond~, otherwise~, rest~, ..) => {
      let mut current = join_effect(
        effect_of(analyzer, cond),
        effect_of(analyzer, rest),
      )
      match otherwise {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      current
    }
    While(cond~, body~, else_~, ..) => {
      let mut current = join_effect(
        effect_of(analyzer, cond),
        effect_of(analyzer, body),
      )
      current = with_effect(
        current,
        @flow.EffectKind::Diverge,
        "a loop may not terminate",
      )
      match else_ {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      current
    }
    For(init~, cond~, update~, body~, else_~, ..) => {
      let mut current = EffectSummary::empty()
      for pair in init {
        current = join_effect(current, effect_of(analyzer, pair.1))
      }
      match cond {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      current = join_effect(current, effect_of(analyzer, body))
      for u in update {
        current = join_effect(current, effect_of(analyzer, u))
      }
      current = with_effect(
        current,
        @flow.EffectKind::Diverge,
        "a loop may not terminate",
      )
      match else_ {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      current
    }
    ForIn(binders~, iterable~, body~, else_~, ..) => {
      ignore(binders)
      let mut current = join_effect(
        effect_of(analyzer, iterable),
        effect_of(analyzer, body),
      )
      current = with_effect(
        current,
        @flow.EffectKind::Diverge,
        "a loop may not terminate",
      )
      match else_ {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      current
    }
    Return(value~, ..) =>
      match value {
        Some(x) => effect_of(analyzer, x)
        None => EffectSummary::empty()
      }
    Raise(value~, ..) =>
      with_effect(
        effect_of(analyzer, value),
        @flow.EffectKind::Raise,
        "an explicit raise",
      )
    And(lhs~, rhs~, ..) | Or(lhs~, rhs~, ..) =>
      join_effect(effect_of(analyzer, lhs), effect_of(analyzer, rhs))
    Not(value~, ..) => effect_of(analyzer, value)
    Call(receiver~, args~, ..) => {
      let mut current = EffectSummary::empty()
      match receiver {
        Some(x) => current = join_effect(current, effect_of(analyzer, x))
        None => ()
      }
      for arg in args {
        current = join_effect(current, effect_of(analyzer, arg))
      }
      join_effect(current, EffectSummary::unknown("call effects are unknown"))
    }
    Opaque(kind~, parts~, ..) => {
      let mut current = EffectSummary::empty()
      for part in parts {
        current = join_effect(current, effect_of(analyzer, part))
      }
      if kind == "constructor" {
        with_effect(
          current,
          @flow.EffectKind::Allocate,
          "a constructor allocates",
        )
      } else if kind == "array_set" {
        with_effect(current, @flow.EffectKind::WriteState, "an array write")
      } else {
        current
      }
    }
    Unsupported(kind~, ..) =>
      EffectSummary::unknown("unsupported construct `\{kind}`")
    Closure(..) =>
      EffectSummary::unknown("a closure may capture and write state")
  }
}

///|
/// The canonical encoding of a declaration, owned by `semantic` and supplied
/// to `reason` as an opaque string. It is length-framed, so no two declarations
/// can share an encoding by moving a character across a field boundary.
fn declaration_identity(declaration : @inventory.DeclarationId) -> String {
  fn atom(text : String) -> String {
    @utf8.encode(text).length().to_string() + ":" + text
  }
  let fields = [
    declaration.package_path(),
    declaration.file(),
    declaration.kind().name(),
    declaration.owner(),
    declaration.name(),
    declaration.start_line().to_string(),
    declaration.start_col().to_string(),
  ]
  let body = StringBuilder()
  for field in fields {
    body.write_string(atom(field))
  }
  atom("declaration/v2") + atom(fields.length().to_string()) + body.to_string()
}

///|
fn bool_domain_of(
  analyzer : Analyzer,
  params : Array[Binding],
  key : FunctionKey,
  snapshot_id : String,
  target : String,
) -> (Array[Binding], @reason.Model?) {
  let out : Array[Binding] = []
  for binding in params {
    if binding.mutable {
      continue
    }
    // The type must be the builtin `Bool`: a shadowed or unresolved name is
    // not a proven builtin type, so it stays outside the supported domain.
    match binding.written_type {
      Some(name) if name.name == "Bool" && name.package_alias is None =>
        out.push(binding)
      _ => ()
    }
  }
  // A function without parameters can still have a Boolean condition (`if
  // true`), so the empty domain is a real one-valuation domain and must not
  // index the parameter list. A diagnostic needs a span; the first parameter
  // is used when there is one, otherwise the domain is empty and the
  // diagnostic carries an unknown location.
  let domain_span = if params.length() > 0 {
    params[0].span
  } else {
    @source.Span::{
      file: "",
      start_line: 1,
      start_col: 1,
      end_line: 1,
      end_col: 1,
    }
  }
  if out.length() > model_max_variables {
    analyzer.diagnose(
      "domain_too_large",
      domain_span,
      "\{out.length()} Bool parameters exceed the maximum of \{model_max_variables}",
    )
    return (out, None)
  }
  let bindings = out.map(b => {
    @reason.BindingDescriptor::new(
      name=b.name + "#" + b.id.binder_ordinal.to_string(),
      function_ordinal=b.id.function_ordinal,
      binder_ordinal=b.id.binder_ordinal,
    )
  })
  let model = @reason.Model::program(
    source_snapshot_id=snapshot_id,
    target~,
    declaration=declaration_identity(key.declaration()),
    kind="immutable_bool_parameters",
    semantic_version=model_version,
    assumptions=[
      "the parameters are immutable Bool values", "no unknown aliasing or captured state affects them",
      "the finite domain is enumerated exhaustively",
    ],
    binding_domain=bindings,
    max_variables=model_max_variables,
    evaluation_budget=model_evaluation_budget,
  ) catch {
    e => {
      analyzer.diagnose("invalid_domain", domain_span, "\{e}")
      return (out, None)
    }
  }
  (out, Some(model))
}

///|
fn analyze(
  raw : RawFunction,
  snapshot_id : String,
  target : String,
) -> SemanticModel {
  let function = raw.function
  let analyzer : Analyzer = {
    next_definition: 0,
    next_region: 0,
    next_condition: 0,
    loop_conservative: false,
    bindings: Map([]),
    definitions: [],
    conditions: [],
    regions: [],
    region_effects: [],
    diagnostics: [],
    substitutions: Map([]),
    path: [],
  }
  ignore(analyzer.region(FunctionEntry, function.span, None))
  let params : Array[Binding] = []
  for binder in function.params {
    collect_binding(analyzer, binder, Parameter)
    params.push(analyzer.bindings[binder.id])
  }
  match function.body {
    Extern => {
      let key = raw.key
      return {
        key,
        file: raw.file,
        params,
        bindings: analyzer.bindings.values().collect(),
        definitions: [],
        conditions: [],
        regions: analyzer.regions,
        region_effects: analyzer.region_effects,
        effect: EffectSummary::unknown("extern function"),
        bool_domain: [],
        domain_model: None,
        diagnostics: analyzer.diagnostics,
        loop_conservative: false,
      }
    }
    Code(body) => {
      collect_bindings(analyzer, body)
      let (bool_domain, model) = bool_domain_of(
        analyzer,
        params,
        raw.key,
        snapshot_id,
        target,
      )
      let binding_vars : Map[@syntax.BindingId, @reason.VarId] = Map([])
      match model {
        Some(m) => {
          let variables = m.domain().variables()
          for i in 0..<bool_domain.length() {
            binding_vars[bool_domain[i].id] = variables[i]
          }
        }
        None => ()
      }
      let state : State = { values: Map([]), invalidated: Map([]), }
      for binder in function.params {
        let def = analyzer.add_definition(binder.id, Parameter, binder.span)
        state.values[binder.id] = [def]
      }
      ignore(analyze_expr(analyzer, body, state, binding_vars, model))
      let effect = effect_of(analyzer, body)
      {
        key: raw.key,
        file: raw.file,
        params,
        bindings: analyzer.bindings.values().collect(),
        definitions: analyzer.definitions,
        conditions: analyzer.conditions,
        regions: analyzer.regions,
        region_effects: analyzer.region_effects,
        effect,
        bool_domain,
        domain_model: model,
        diagnostics: analyzer.diagnostics,
        loop_conservative: analyzer.loop_conservative,
      }
    }
  }
}

///|
/// The possible effects of one structurally-delimited region.
#derive(Debug)
pub struct RegionEffect {
  kind : String
  span : @source.Span
  effect : EffectSummary
}

///|
pub fn RegionEffect::kind(self : RegionEffect) -> String {
  self.kind
}

///|
pub fn RegionEffect::span(self : RegionEffect) -> @source.Span {
  self.span
}

///|
pub fn RegionEffect::effect(self : RegionEffect) -> EffectSummary {
  self.effect
}

///|
pub fn SemanticModel::region_effects(
  self : SemanticModel,
) -> Array[RegionEffect] {
  self.region_effects.copy()
}

///|
fn record_effect(
  analyzer : Analyzer,
  kind : String,
  span : @source.Span,
  expr : @syntax.SemExpr,
) -> Unit {
  analyzer.region_effects.push({
    kind,
    span,
    effect: effect_of(analyzer, expr),
  })
}

///|
pub fn SemanticModel::definitions(self : SemanticModel) -> Array[Definition] {
  self.definitions.copy()
}
