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
  priv bool_path : BoolPath?
  priv path_model : @reason.ModelIdentity?
  /// The exact branch decisions the path premise was built from, as text:
  /// `root`, `c<index>@<line>:<col>:<+|->`, and `join(` ... `)` brackets.
  priv path_provenance : Array[String]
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
/// Independent path propositions for this condition. These are model-scoped,
/// not global equality or transformation correctness. A mismatched model is
/// treated as unavailable. Do not serialize these as candidate-wide proofs.
pub fn ConditionFact::local_path_decisions(
  self : ConditionFact,
  model : @reason.Model?,
) -> (@reason.Decision, @reason.Decision, @reason.Decision) {
  let exact = match model {
    Some(domain) if self.path_model == Some(domain.identity()) => Some(domain)
    _ => None
  }
  let premise = self.bool_path.map(path => path.premise)
  path_decisions(exact, premise, self.formula)
}

///|
/// The path premise at this condition's evaluation point, as a fully
/// parenthesized formula over the model's variable names. `None` means the
/// path is unavailable; it is never reported as `true`.
pub fn ConditionFact::path_formula_text(self : ConditionFact) -> String? {
  self.bool_path.map(path => formula_text(path.premise))
}

///|
/// The exact decisions the path premise was built from. Empty when the path
/// is unavailable.
pub fn ConditionFact::path_provenance(self : ConditionFact) -> Array[String] {
  self.path_provenance.copy()
}

///|
/// The identity of the model the path premise was established under.
pub fn ConditionFact::path_model(
  self : ConditionFact,
) -> @reason.ModelIdentity? {
  self.path_model
}

///|
/// Canonical text of a formula: constants, variable names, `!`, and fully
/// parenthesized binary connectives, so the text determines the tree.
pub fn formula_text(formula : @reason.Formula) -> String {
  match formula {
    True => "true"
    False => "false"
    Atom(v) => v.name
    Not(inner) => "!" + formula_text(inner)
    And(a, b) => "(" + formula_text(a) + " && " + formula_text(b) + ")"
    Or(a, b) => "(" + formula_text(a) + " || " + formula_text(b) + ")"
  }
}

///|
fn provenance_text(
  conditions : Array[ConditionFact],
  origin : BoolPathOrigin,
  out : Array[String],
) -> Unit {
  match origin {
    Root => out.push("root")
    Step(parent, step) => {
      provenance_text(conditions, parent, out)
      let at = if step.condition >= 0 && step.condition < conditions.length() {
        let span = conditions[step.condition].span
        "@\{span.start_line}:\{span.start_col}"
      } else {
        "@?"
      }
      let sign = if step.positive { "+" } else { "-" }
      out.push("c\{step.condition}\{at}:\{sign}")
    }
    Joined(a, b) => {
      out.push("join(")
      provenance_text(conditions, a, out)
      out.push("|")
      provenance_text(conditions, b, out)
      out.push(")")
    }
  }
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
/// A value in the small Bool fragment, evaluated at a definition point.
/// Dependencies refer to exact lexical bindings and reaching definition ids.
/// The arrays are immutable by convention and copied at state boundaries.
#derive(Eq)
priv struct BoolProjection {
  formula : @reason.Formula
  dependencies : Array[(@syntax.BindingId, Int32)]
  depth : Int32
  nodes : Int32
}

///|
#derive(Eq)
priv struct BoolAlias {
  definition : Int32
  model : @reason.ModelIdentity
  span : @source.Span
  value : BoolProjection
}

///|
fn BoolProjection::copy(self : BoolProjection) -> BoolProjection {
  {
    formula: self.formula,
    dependencies: self.dependencies.copy(),
    depth: self.depth,
    nodes: self.nodes,
  }
}

///|
fn BoolAlias::copy(self : BoolAlias) -> BoolAlias {
  {
    definition: self.definition,
    model: self.model,
    span: self.span,
    value: self.value.copy(),
  }
}

///|
fn state_single_definition(
  state : State,
  binding : @syntax.BindingId,
) -> Int32? {
  if state.invalidated.contains(binding) {
    return None
  }
  match state.values.get(binding) {
    Some([id]) => Some(id)
    _ => None
  }
}

///|
fn alias_reaches(
  state : State,
  binding : @syntax.BindingId,
  bool_alias : BoolAlias,
) -> Bool {
  state_single_definition(state, binding) == Some(bool_alias.definition) &&
  bool_alias.value.dependencies
  .iter()
  .all(dep => state_single_definition(state, dep.0) == Some(dep.1))
}

///|
fn alias_dependencies(
  a : Array[(@syntax.BindingId, Int32)],
  b : Array[(@syntax.BindingId, Int32)],
) -> Array[(@syntax.BindingId, Int32)] {
  let out = a.copy()
  for dep in b {
    if !out.contains(dep) {
      out.push(dep)
    }
  }
  out
}

///|
fn reject_projection(
  reasons : Array[String],
  reason : String,
) -> BoolProjection? {
  if !reasons.contains(reason) {
    reasons.push(reason)
  }
  None
}

///|
/// The budget charges every visited syntax node and every expanded formula
/// node. Alias expansion reuses an immutable formula, but still pays its
/// expanded size before returning it. No arbitrary expression becomes an atom.
fn project_bool(
  analyzer : Analyzer,
  state : State,
  model : @reason.Model?,
  binding_vars : Map[@syntax.BindingId, @reason.VarId],
  expr : @syntax.SemExpr,
) -> (BoolProjection?, Array[String]) {
  let reasons : Array[String] = []
  let domain = match model {
    None => return (None, ["no finite Boolean model"])
    Some(domain) => domain
  }
  let budget : Array[Int32] = [formula_node_limit]
  fn go(e : @syntax.SemExpr) -> BoolProjection? {
    if budget[0] <= 0 {
      return reject_projection(
        reasons,
        "the condition formula exceeds \{formula_node_limit} nodes",
      )
    }
    budget[0] -= 1
    match e {
      BoolLit(value~, ..) =>
        Some({
          formula: @reason.Formula::from_bool(value),
          dependencies: [],
          depth: 0,
          nodes: 1,
        })
      Var(binding=Some(id), name~, ..) => {
        let def = match state_single_definition(state, id) {
          Some(def) => def
          None =>
            return reject_projection(
              reasons,
              "variable \{name} has no unique valid reaching definition",
            )
        }
        match binding_vars.get(id) {
          Some(variable) => {
            // Only exact immutable Bool parameters enter binding_vars.
            if def < 0 ||
              def >= analyzer.definitions.length() ||
              !(analyzer.definitions[def].kind is Parameter) {
              return reject_projection(
                reasons,
                "parameter \{name} no longer has its parameter definition",
              )
            }
            Some({
              formula: @reason.Formula::atom(variable),
              dependencies: [(id, def)],
              depth: 0,
              nodes: 1,
            })
          }
          None =>
            match state.aliases.get(id) {
              None =>
                reject_projection(
                  reasons,
                  "variable \{name} has no validated Bool alias (or nests deeper than \{substitution_depth} definitions)",
                )
              Some(found) => {
                if found.model != domain.identity() ||
                  !alias_reaches(state, id, found) {
                  return reject_projection(
                    reasons,
                    "the Bool alias \{name} is not valid in this reaching state and model",
                  )
                }
                if found.value.depth > substitution_depth {
                  return reject_projection(
                    reasons,
                    "the local Bool alias \{name} nests deeper than \{substitution_depth} definitions",
                  )
                }
                let extra = found.value.nodes - 1
                if extra > budget[0] {
                  return reject_projection(
                    reasons,
                    "the condition formula exceeds \{formula_node_limit} nodes",
                  )
                }
                budget[0] -= extra
                Some({
                  formula: found.value.formula,
                  dependencies: alias_dependencies(
                    [(id, def)],
                    found.value.dependencies,
                  ),
                  depth: found.value.depth,
                  nodes: found.value.nodes,
                })
              }
            }
        }
      }
      Var(binding=None, name~, ..) =>
        reject_projection(reasons, "free name \{name} is not a Bool parameter")
      Not(value~, ..) =>
        match go(value) {
          Some(inner) =>
            Some({
              formula: @reason.Formula::Not(inner.formula),
              dependencies: inner.dependencies,
              depth: inner.depth,
              nodes: 1 + inner.nodes,
            })
          None => None
        }
      And(lhs~, rhs~, ..) | Or(lhs~, rhs~, ..) =>
        match (go(lhs), go(rhs)) {
          (Some(a), Some(b)) => {
            let formula = match e {
              And(..) => @reason.Formula::And(a.formula, b.formula)
              _ => @reason.Formula::Or(a.formula, b.formula)
            }
            Some({
              formula,
              dependencies: alias_dependencies(a.dependencies, b.dependencies),
              depth: if a.depth > b.depth {
                a.depth
              } else {
                b.depth
              },
              nodes: 1 + a.nodes + b.nodes,
            })
          }
          _ => None
        }
      Opaque(text~, ..) =>
        reject_projection(reasons, "opaque predicate `\{text}`")
      Unsupported(kind~, ..) =>
        reject_projection(reasons, "unsupported \{kind}")
      Call(callee~, ..) =>
        reject_projection(reasons, "call `\{callee}` is not a Bool connective")
      _ => reject_projection(reasons, "expression is not in the Boolean subset")
    }
  }
  let result = go(expr)
  (result, reasons)
}

///|
/// Only an unannotated, single simple immutable let is admitted here.
/// An explicit annotation is conservative until builtin type resolution is
/// available; the initializer itself must project to the supported Bool model.
fn admit_bool_alias(
  state : State,
  binders : Array[@syntax.SemBinder],
  value : BoolProjection?,
  model : @reason.Model?,
) -> Unit {
  match (binders, value, model) {
    ([binder], Some(value), Some(domain)) => {
      if binder.mutable ||
        !binder.simple_name() ||
        binder.written_type is Some(_) ||
        state.in_loop ||
        value.depth >= substitution_depth {
        return
      }
      match state_single_definition(state, binder.id) {
        Some(definition) =>
          if value.dependencies
            .iter()
            .all(dep => state_single_definition(state, dep.0) == Some(dep.1)) {
            state.aliases[binder.id] = {
              definition,
              model: domain.identity(),
              span: binder.span,
              value: {
                formula: value.formula,
                dependencies: value.dependencies.copy(),
                depth: value.depth + 1,
                nodes: value.nodes,
              },
            }
          }
        None => ()
      }
    }
    _ => ()
  }
}

///|
/// The path is an overapproximation of valuations reaching a site. Unknown
/// is None, never True. Joined provenance is a tree, not a conjunction of
/// unrelated source conditions.
#derive(Eq, Debug)
priv enum BoolPathOrigin {
  Root
  Step(BoolPathOrigin, PathFact)
  Joined(BoolPathOrigin, BoolPathOrigin)
}

///|
#derive(Eq, Debug)
priv struct BoolPath {
  premise : @reason.Formula
  nodes : Int32
  origin : BoolPathOrigin
}

///|
fn path_join(a : BoolPath?, b : BoolPath?) -> BoolPath? {
  match (a, b) {
    (Some(x), Some(y)) => {
      if x == y {
        return Some(x)
      }
      if x.nodes + y.nodes + 1 > formula_node_limit {
        return None
      }
      Some({
        premise: @reason.Formula::Or(x.premise, y.premise),
        nodes: x.nodes + y.nodes + 1,
        origin: Joined(x.origin, y.origin),
      })
    }
    _ => None
  }
}

///|
fn path_branch(
  state : State,
  decided : Int32,
  positive : Bool,
  fact : BoolProjection?,
) -> State {
  let out = state_copy(state)
  match (state.bool_path, fact) {
    (Some(path), Some(value)) => {
      let added = value.nodes + (if positive { 1 } else { 2 })
      if path.nodes + added > formula_node_limit {
        out.bool_path = None
      } else {
        let formula = if positive {
          value.formula
        } else {
          @reason.Formula::Not(value.formula)
        }
        let step : PathFact = { condition: decided, positive, }
        out.bool_path = Some({
          premise: @reason.Formula::And(path.premise, formula),
          nodes: path.nodes + added,
          origin: Step(path.origin, step),
        })
      }
    }
    _ => out.bool_path = None
  }
  out
}

///|
/// A conservative boundary. We do not have a general control/alias engine;
/// discarding these facts is safer than pretending a call or loop is pure.
fn forget_bool_facts(state : State) -> Unit {
  state.aliases = Map([])
  state.bool_path = None
}

///|
/// Only direct syntactic termination is established here. Unknown control
/// transfers, calls and nested blocks do not count as a termination proof.
fn guard_terminates(expr : @syntax.SemExpr) -> Bool {
  match expr {
    Return(..) | Raise(..) => true
    // Items of a sequence run in order; once one of them returns or raises,
    // control never falls through to the code after the guard. Any earlier
    // item that escapes (break, continue, another return) does not reach it
    // either. Nested blocks other than a plain sequence are not inspected.
    Seq(items~, ..) => items.iter().any(guard_terminates)
    // `let x = v; rest` evaluates `v` and then always runs its body.
    Let(body~, ..) => guard_terminates(body)
    _ => false
  }
}

///|
/// Local semantic decisions, separate from global predicate equivalence.
/// A contradiction is about this finite path abstraction, not a general CFG.
/// Never infer an actionable implication from an unsat path.
fn path_decisions(
  model : @reason.Model?,
  path : @reason.Formula?,
  condition : @reason.Formula?,
) -> (@reason.Decision, @reason.Decision, @reason.Decision) {
  let domain = match model {
    Some(model) => model
    None => {
      let u : @reason.Decision = Unknown(reason="no exact finite Boolean model")
      return (u, u, u)
    }
  }
  let premise = match path {
    Some(path) => path
    None => {
      let u : @reason.Decision = Unknown(reason="path facts unavailable")
      return (u, u, u)
    }
  }
  let unsat = @reason.contradiction(domain, premise)
  match unsat {
    Proven(..) => {
      let u : @reason.Decision = Unknown(reason="unreachable_path")
      (unsat, u, u)
    }
    Unknown(..) => {
      let u : @reason.Decision = Unknown(
        reason="path satisfiability is unknown",
      )
      (unsat, u, u)
    }
    Refuted(..) =>
      match condition {
        None => {
          let u : @reason.Decision = Unknown(
            reason="condition outside the supported Boolean model",
          )
          (unsat, u, u)
        }
        Some(formula) =>
          (
            unsat,
            @reason.implies(domain, premise, formula),
            @reason.implies(domain, premise, @reason.Formula::Not(formula)),
          )
      }
  }
}

///|
/// The mutable analysis state.
priv struct State {
  values : Map[@syntax.BindingId, Array[Int32]]
  invalidated : Map[@syntax.BindingId, String]
  mut aliases : Map[@syntax.BindingId, BoolAlias]
  mut in_loop : Bool
  mut bool_path : BoolPath?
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
  let aliases : Map[@syntax.BindingId, BoolAlias] = Map([])
  for binding, record in state.aliases {
    aliases[binding] = record.copy()
  }
  {
    values,
    invalidated,
    aliases,
    in_loop: state.in_loop,
    bool_path: state.bool_path,
  }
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
  let joined : State = {
    values,
    invalidated,
    aliases: Map([]),
    in_loop: a.in_loop || b.in_loop,
    bool_path: path_join(a.bool_path, b.bool_path),
  }
  for binding, record in a.aliases {
    match b.aliases.get(binding) {
      Some(other) if other == record && alias_reaches(joined, binding, record) =>
        joined.aliases[binding] = record.copy()
      _ => ()
    }
  }
  joined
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
  forget_bool_facts(state)
  for binding, info in analyzer.bindings {
    if info.mutable {
      state.invalidated[binding] = reason
    }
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
) -> Int32 {
  let before = state_copy(state)
  let (projected, unsupported) = project_bool(
    analyzer, before, model, binding_vars, expr,
  )
  let used = used_bindings(expr)
  let formula = match projected {
    Some(value) => {
      for dep in value.dependencies {
        if !used.contains(dep.0) {
          used.push(dep.0)
        }
      }
      Some(value.formula)
    }
    None => None
  }
  let facts = used.map(id => value_fact(analyzer, before, id))
  let atoms = match formula {
    Some(f) => f.atoms().map(v => v.name)
    None => []
  }
  let path_provenance : Array[String] = []
  match before.bool_path {
    Some(path) =>
      provenance_text(analyzer.conditions, path.origin, path_provenance)
    None => ()
  }
  let index = analyzer.next_condition
  analyzer.conditions.push({
    index,
    text,
    span,
    region,
    formula,
    atoms,
    bindings: facts,
    unsupported,
    path: analyzer.path.copy(),
    bool_path: before.bool_path,
    path_model: model.map(domain => domain.identity()),
    path_provenance,
  })
  analyzer.next_condition += 1
  index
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
    BoolLit(..) | Unit(_) | Var(..) => state
    Closure(..) => {
      forget_bool_facts(state)
      state
    }
    Let(bindings~, value~, body~, ..) => {
      let (initializer, _) = project_bool(
        analyzer, state, model, binding_vars, value,
      )
      let after_value = analyze_expr(
        analyzer, value, state, binding_vars, model,
      )
      bind_definitions(analyzer, after_value, bindings, Initial)
      admit_bool_alias(after_value, bindings, initializer, model)
      let result = analyze_expr(
        analyzer, body, after_value, binding_vars, model,
      )
      for binder in bindings {
        ignore(result.aliases.remove(binder.id))
        // Preserve the pre-existing reaching-definition representation. Only
        // the alias map is lexical; invalid local references cannot be resolved
        // by the parser outside this scope.
      }
      result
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
          // Assignment to an ordinary local does not alter immutable Bool
          // parameter valuations. Any dependent alias is rejected on use.
          ignore(after_value.aliases.remove(id))
          if binding_vars.contains(id) {
            forget_bool_facts(after_value)
          }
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
      let (formula, _) = project_bool(
        analyzer, state, model, binding_vars, cond,
      )
      // The exact identity of this condition, returned by the call that
      // records it, before the condition itself is walked recursively.
      let decided = analyze_condition(
        analyzer, cond, cond_text, span, cond_region, state, binding_vars, model,
      )
      let after_cond = analyze_expr(
        analyzer,
        cond,
        state_copy(state),
        binding_vars,
        model,
      )
      let then_input = path_branch(after_cond, decided, true, formula)
      analyzer.path.push({ condition: decided, positive: true, })
      let then_state = analyze_expr(
        analyzer, then_, then_input, binding_vars, model,
      )
      ignore(analyzer.path.pop())
      record_effect(analyzer, "if_then", span, then_)
      match else_ {
        Some(x) => record_effect(analyzer, "if_else", span, x)
        None => ()
      }
      let else_input = path_branch(after_cond, decided, false, formula)
      let else_state = match else_ {
        Some(x) => {
          analyzer.path.push({ condition: decided, positive: false, })
          let result = analyze_expr(
            analyzer, x, else_input, binding_vars, model,
          )
          ignore(analyzer.path.pop())
          result
        }
        None => else_input
      }
      state_join(then_state, else_state)
    }
    Guard(cond~, cond_text~, binders~, otherwise~, rest~, span~) => {
      let region = analyzer.region(ConditionalEvaluation, span, Some(0))
      let (formula, _) = project_bool(
        analyzer, state, model, binding_vars, cond,
      )
      let decided = analyze_condition(
        analyzer, cond, cond_text, span, region, state, binding_vars, model,
      )
      let after_cond = analyze_expr(
        analyzer,
        cond,
        state_copy(state),
        binding_vars,
        model,
      )
      // Guard patterns are not Bool conditions. Do not infer their polarity.
      let condition = if binders.length() == 0 { formula } else { None }
      let failure_input = path_branch(after_cond, decided, false, condition)
      // A guard with no `else` aborts when its condition fails, so the rest
      // is reached only on the positive branch.
      let terminates = match otherwise {
        Some(x) => guard_terminates(x)
        None => true
      }
      let otherwise_state = match otherwise {
        Some(x) => {
          analyzer.path.push({ condition: decided, positive: false, })
          let result = analyze_expr(
            analyzer, x, failure_input, binding_vars, model,
          )
          ignore(analyzer.path.pop())
          result
        }
        None => failure_input
      }
      let rest_state = if terminates {
        path_branch(after_cond, decided, true, condition)
      } else {
        let input = state_copy(after_cond)
        input.bool_path = None
        input
      }
      bind_definitions(analyzer, rest_state, binders, Initial)
      if terminates {
        analyzer.path.push({ condition: decided, positive: true, })
      }
      let rest_state = analyze_expr(
        analyzer, rest, rest_state, binding_vars, model,
      )
      if terminates {
        ignore(analyzer.path.pop())
      }
      let joined = state_join(otherwise_state, rest_state)
      // Preserve the existing reaching-definition join. Only the path of a
      // known terminating failure branch can be excluded from the path join.
      if terminates {
        joined.bool_path = rest_state.bool_path
      }
      joined
    }
    While(cond~, cond_text~, body~, else_~, span~) => {
      let was_in_loop = state.in_loop
      state.in_loop = true
      forget_bool_facts(state)
      analyzer.loop_conservative = true
      let cond_region = analyzer.region(LoopCondition, span, Some(0))
      ignore(
        analyze_condition(
          analyzer, cond, cond_text, span, cond_region, state, binding_vars, model,
        ),
      )
      // No path decision is used for loops; no post-walk index is computed.
      let after_cond = analyze_expr(
        analyzer,
        cond,
        state_copy(state),
        binding_vars,
        model,
      )
      ignore(analyzer.region(LoopBody, span, Some(0)))
      record_effect(analyzer, "loop_body", span, body)
      let body_state = analyze_expr(
        analyzer,
        body,
        state_copy(after_cond),
        binding_vars,
        model,
      )
      let joined = state_join(after_cond, body_state)
      let result = match else_ {
        Some(x) => {
          ignore(analyzer.region(NormalLoopExit, span, Some(0)))
          analyze_expr(analyzer, x, joined, binding_vars, model)
        }
        None => joined
      }
      result.in_loop = was_in_loop
      forget_bool_facts(result)
      result
    }
    For(init~, cond~, cond_text~, update~, body~, else_~, span~) => {
      let was_in_loop = state.in_loop
      state.in_loop = true
      forget_bool_facts(state)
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
          ignore(
            analyze_condition(
              analyzer, c, cond_text, span, cond_region, current, binding_vars, model,
            ),
          )
        None => ()
      }
      let after_cond = match cond {
        Some(c) =>
          analyze_expr(analyzer, c, state_copy(current), binding_vars, model)
        None => current
      }
      ignore(analyzer.region(LoopBody, span, Some(0)))
      record_effect(analyzer, "loop_body", span, body)
      let body_state = analyze_expr(
        analyzer,
        body,
        state_copy(after_cond),
        binding_vars,
        model,
      )
      ignore(analyzer.region(LoopUpdate, span, Some(0)))
      let mut updated = body_state
      for u in update {
        updated = analyze_expr(analyzer, u, updated, binding_vars, model)
      }
      let joined = state_join(after_cond, updated)
      let result = match else_ {
        Some(x) => {
          ignore(analyzer.region(NormalLoopExit, span, Some(0)))
          analyze_expr(analyzer, x, joined, binding_vars, model)
        }
        None => joined
      }
      result.in_loop = was_in_loop
      forget_bool_facts(result)
      result
    }
    ForIn(binders~, iterable~, body~, else_~, span~, ..) => {
      let was_in_loop = state.in_loop
      state.in_loop = true
      forget_bool_facts(state)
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
      let result = match else_ {
        Some(x) => {
          ignore(analyzer.region(NormalLoopExit, span, Some(0)))
          analyze_expr(analyzer, x, joined, binding_vars, model)
        }
        None => joined
      }
      result.in_loop = was_in_loop
      forget_bool_facts(result)
      result
    }
    Return(value~, ..) => {
      let result = match value {
        Some(x) => analyze_expr(analyzer, x, state, binding_vars, model)
        None => state
      }
      result.bool_path = None
      result
    }
    Raise(value~, ..) => {
      let result = analyze_expr(analyzer, value, state, binding_vars, model)
      result.bool_path = None
      result
    }
    And(lhs~, rhs~, ..) | Or(lhs~, rhs~, ..) => {
      let after_lhs = analyze_expr(analyzer, lhs, state, binding_vars, model)
      let rhs_state = state_copy(after_lhs)
      rhs_state.bool_path = None
      let after_rhs = analyze_expr(
        analyzer, rhs, rhs_state, binding_vars, model,
      )
      // Bool connectives in the supported pure fragment do not invalidate
      // the enclosing path. Other RHS expressions may have side effects.
      let (pure, _) = project_bool(
        analyzer, after_lhs, model, binding_vars, rhs,
      )
      if pure is Some(_) {
        after_rhs.bool_path = after_lhs.bool_path
      }
      state_join(after_lhs, after_rhs)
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
      if kind != "literal" {
        forget_bool_facts(state)
      }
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
      forget_bool_facts(state)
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
      let state : State = {
        values: Map([]),
        invalidated: Map([]),
        aliases: Map([]),
        in_loop: false,
        bool_path: Some({
          premise: @reason.Formula::True,
          nodes: 1,
          origin: Root,
        }),
      }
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
