// Finite Boolean reasoning with exhaustive enumeration. There is no SMT
// solver and no approximation: a formula outside the supported language is
// `Unknown`, never a Boolean atom. Every proof names its finite domain and
// the number of assignments checked.

///|
/// A Boolean variable in a finite domain.
#derive(Eq, Debug)
pub struct VarId {
  index : Int32
  name : String
  /// The model that owns this variable, structurally.
  model : ModelIdentity
  /// The lexical binding this variable names.
  binding_function : Int32
  binding_ordinal : Int32
}

///|
pub fn VarId::new(
  index~ : Int32,
  name~ : String,
  model~ : ModelIdentity,
  binding_function~ : Int32,
  binding_ordinal~ : Int32,
) -> VarId {
  { index, name, model, binding_function, binding_ordinal, }
}

///|
pub fn VarId::index(self : VarId) -> Int32 {
  self.index
}

///|
pub fn VarId::name(self : VarId) -> String {
  self.name
}

///|
pub fn VarId::model(self : VarId) -> ModelIdentity {
  self.model
}

///|
pub fn VarId::binding_function(self : VarId) -> Int32 {
  self.binding_function
}

///|
pub fn VarId::binding_ordinal(self : VarId) -> Int32 {
  self.binding_ordinal
}

///|
/// A finite Boolean formula.
#derive(Eq, Debug)
pub(all) enum Formula {
  True
  False
  Atom(VarId)
  Not(Formula)
  And(Formula, Formula)
  Or(Formula, Formula)
}

///|
pub fn Formula::atom(variable : VarId) -> Formula {
  Atom(variable)
}

///|
pub fn Formula::from_bool(value : Bool) -> Formula {
  if value {
    True
  } else {
    False
  }
}

///|
/// The atoms of a formula, in first-appearance order, without duplicates.
pub fn Formula::atoms(self : Formula) -> Array[VarId] {
  let out : Array[VarId] = []
  fn visit(formula : Formula) -> Unit {
    match formula {
      Atom(variable) => if !out.contains(variable) { out.push(variable) }
      Not(inner) => visit(inner)
      And(lhs, rhs) | Or(lhs, rhs) => {
        visit(lhs)
        visit(rhs)
      }
      _ => ()
    }
  }
  visit(self)
  out
}

///|
/// A finite domain: a name for the model, its assumptions, and an ordered
/// list of Boolean variables. Order defines the bit of each variable.
#derive(Eq, Debug)
pub struct Domain {
  variables : Array[VarId]
}

///|
pub fn Domain::empty() -> Domain {
  { variables: [], }
}

///|
pub fn Domain::variables(self : Domain) -> Array[VarId] {
  self.variables.copy()
}

///|
pub fn Domain::length(self : Domain) -> Int32 {
  self.variables.length()
}

///|
/// Looks up a variable by name.
pub fn Domain::variable(self : Domain, name : String) -> VarId? {
  for variable in self.variables {
    if variable.name == name {
      return Some(variable)
    }
  }
  None
}

///|
/// A model: a structural identity and the finite domain it defines. The
/// identity is an explicit part of every proof.
#derive(Eq, Debug)
pub struct Model {
  identity : ModelIdentity
  domain : Domain
}

///|
pub suberror ReasonError {
  InvalidDomain(message~ : String)
  IncompatibleModels(message~ : String)
}

///|
pub impl Show for ReasonError with fn output(self, logger) {
  match self {
    InvalidDomain(message~) => logger.write_string("invalid domain: \{message}")
    IncompatibleModels(message~) =>
      logger.write_string("incompatible models: \{message}")
  }
}

///|
fn validate_domain(
  bindings : Array[BindingDescriptor],
  max_variables : Int32,
) -> Unit raise ReasonError {
  if max_variables < 1 || max_variables > max_supported_variables {
    raise InvalidDomain(
      message="max_variables must be in 1..\{max_supported_variables}, got \{max_variables}",
    )
  }
  if bindings.length() > max_variables {
    raise InvalidDomain(
      message="\{bindings.length()} variables exceed the limit \{max_variables}",
    )
  }
  let names : Map[String, Unit] = Map([])
  let keys : Map[(Int32, Int32), Unit] = Map([])
  for binding in bindings {
    if binding.name == "" {
      raise InvalidDomain(message="a variable name is empty")
    }
    if names.contains(binding.name) {
      raise InvalidDomain(message="duplicate variable \{binding.name}")
    }
    names[binding.name] = ()
    let key = binding.binding()
    if keys.contains(key) {
      raise InvalidDomain(
        message="duplicate binding \{key.0}:\{key.1} in the domain",
      )
    }
    keys[key] = ()
  }
}

///|
/// Builds the domain of an identity: one variable per binding, in order, each
/// owned by the whole identity. There is no fallback binding ordinal.
fn model_of(identity : ModelIdentity) -> Model {
  let bindings = identity.binding_domain()
  let variables : Array[VarId] = []
  for i in 0..<bindings.length() {
    let binding = bindings[i]
    variables.push(
      VarId::new(
        index=i,
        name=binding.name,
        model=identity,
        binding_function=binding.function_ordinal,
        binding_ordinal=binding.binder_ordinal,
      ),
    )
  }
  { identity, domain: { variables, }, }
}

///|
/// A model of a concrete program function. The identity must name its source
/// snapshot, target and exact declaration: a model with unknown origin cannot
/// be used as a program claim.
pub fn Model::program(
  source_snapshot_id~ : String,
  target~ : String,
  declaration~ : String,
  kind~ : String,
  semantic_version~ : String,
  assumptions~ : Array[String],
  binding_domain~ : Array[BindingDescriptor],
  max_variables~ : Int32,
  evaluation_budget~ : Int32,
) -> Model raise ReasonError {
  if source_snapshot_id == "" {
    raise InvalidDomain(
      message="a program model needs an exact source snapshot id",
    )
  }
  if declaration == "" {
    raise InvalidDomain(
      message="a program model needs an exact declaration encoding",
    )
  }
  if target == "" {
    raise InvalidDomain(message="a program model needs a target")
  }
  if evaluation_budget < 1 {
    raise InvalidDomain(message="the evaluation budget must be positive")
  }
  validate_domain(binding_domain, max_variables)
  model_of(
    Program(
      source_snapshot_id~,
      target~,
      declaration~,
      kind~,
      semantic_version~,
      max_variables~,
      evaluation_budget~,
      assumptions=assumptions.copy(),
      binding_domain=binding_domain.copy(),
    ),
  )
}

///|
/// A synthetic model for abstract reasoning. It names its namespace explicitly
/// and can never be presented as a model of a program function.
pub fn Model::synthetic(
  namespace_name~ : String,
  kind~ : String,
  assumptions~ : Array[String],
  binding_domain~ : Array[BindingDescriptor],
  max_variables~ : Int32,
  evaluation_budget~ : Int32,
) -> Model raise ReasonError {
  if namespace_name == "" {
    raise InvalidDomain(message="an abstract model needs a namespace")
  }
  if evaluation_budget < 1 {
    raise InvalidDomain(message="the evaluation budget must be positive")
  }
  validate_domain(binding_domain, max_variables)
  model_of(
    Abstract(
      namespace_name~,
      kind~,
      max_variables~,
      evaluation_budget~,
      assumptions=assumptions.copy(),
      binding_domain=binding_domain.copy(),
    ),
  )
}

///|
pub fn Model::identity(self : Model) -> ModelIdentity {
  self.identity
}

///|
/// The canonical text of the identity, for proofs and records.
pub fn Model::identity_text(self : Model) -> String {
  self.identity.text()
}

///|
pub fn Model::id(self : Model) -> String {
  match self.identity {
    Program(declaration~, kind~, ..) => declaration + "#" + kind
    Abstract(namespace_name~, kind~, ..) => namespace_name + "#" + kind
  }
}

///|
pub fn Model::kind(self : Model) -> String {
  self.identity.kind()
}

///|
pub fn Model::assumptions(self : Model) -> Array[String] {
  self.identity.assumptions()
}

///|
pub fn Model::domain(self : Model) -> Domain {
  self.domain
}

///|
pub fn Model::max_variables(self : Model) -> Int32 {
  self.identity.max_variables()
}

///|
pub fn Model::budget(self : Model) -> Int32 {
  self.identity.evaluation_budget()
}

///|
/// Rejects comparing two models that are not the same model. Equal ids or
/// equal display names are not enough: the whole identity must match.
pub fn Model::compatible(self : Model, other : Model) -> Unit raise ReasonError {
  if self.identity != other.identity {
    raise IncompatibleModels(
      message="the model identities differ: \{self.identity.text()} vs \{other.identity.text()}",
    )
  }
  if self.domain != other.domain {
    raise IncompatibleModels(message="the finite domains differ")
  }
}

///|
/// The verification evidence of a decision.
#derive(Eq, Debug)
pub struct Proof {
  verification_method : String
  model : String
  assumptions : Array[String]
  domain_size : Int32
  assignments_checked : Int32
}

///|
pub fn Proof::verification_method(self : Proof) -> String {
  self.verification_method
}

///|
pub fn Proof::model(self : Proof) -> String {
  self.model
}

///|
pub fn Proof::assumptions(self : Proof) -> Array[String] {
  self.assumptions.copy()
}

///|
pub fn Proof::domain_size(self : Proof) -> Int32 {
  self.domain_size
}

///|
pub fn Proof::assignments_checked(self : Proof) -> Int32 {
  self.assignments_checked
}

///|
/// A decision about a proposition. `Proven` carries its evidence and, for a
/// satisfiability claim, a witness; `Refuted` carries a counterexample.
#derive(Eq, Debug)
pub(all) enum Decision {
  Proven(proof~ : Proof, witness~ : Array[(String, Bool)])
  Refuted(counterexample~ : Array[(String, Bool)])
  Unknown(reason~ : String)
}

///|
pub fn Decision::text(self : Decision) -> String {
  match self {
    Proven(..) => "proven"
    Refuted(..) => "refuted"
    Unknown(_) => "unknown"
  }
}

///|
fn proof(model : Model, verification_method : String, checked : Int32) -> Proof {
  {
    verification_method,
    model: model.identity_text(),
    assumptions: model.assumptions(),
    domain_size: model.domain.length(),
    assignments_checked: checked,
  }
}

///|
fn assignment(model : Model, mask : Int32) -> Array[(String, Bool)] {
  let out : Array[(String, Bool)] = []
  for variable in model.domain.variables {
    let value = (mask & (1 << variable.index)) != 0
    out.push((variable.name, value))
  }
  out
}

///|
/// The evaluator used for decisions: bit at `variable.index`.
fn eval_mask(model : Model, formula : Formula, mask : Int32) -> Bool {
  match formula {
    True => true
    False => false
    Atom(variable) => (mask & (1 << variable.index)) != 0
    Not(inner) => !eval_mask(model, inner, mask)
    And(lhs, rhs) => eval_mask(model, lhs, mask) && eval_mask(model, rhs, mask)
    Or(lhs, rhs) => eval_mask(model, lhs, mask) || eval_mask(model, rhs, mask)
  }
}

///|
/// An independent reference evaluator: an explicit map from variable to
/// value, and a separate structural traversal. Tests compare it with
/// `eval_mask` over every assignment of small domains.
pub fn eval_reference(
  formula : Formula,
  assignment : Map[Int32, Bool],
) -> Bool? {
  match formula {
    True => Some(true)
    False => Some(false)
    Atom(variable) =>
      match assignment.get(variable.index) {
        Some(value) => Some(value)
        None => None
      }
    Not(inner) =>
      match eval_reference(inner, assignment) {
        Some(value) => Some(!value)
        None => None
      }
    And(lhs, rhs) =>
      match (eval_reference(lhs, assignment), eval_reference(rhs, assignment)) {
        (Some(a), Some(b)) => Some(a && b)
        _ => None
      }
    Or(lhs, rhs) =>
      match (eval_reference(lhs, assignment), eval_reference(rhs, assignment)) {
        (Some(a), Some(b)) => Some(a || b)
        _ => None
      }
  }
}

///|
fn atoms_in_domain(model : Model, formula : Formula) -> Bool {
  formula
  .atoms()
  .iter()
  .all(atom => {
    match model.domain.variables.get(atom.index) {
      Some(variable) => variable == atom
      None => false
    }
  })
}

///|
/// `true` when no assignment of the finite domain satisfies `formula`, with
/// the evidence of the exhaustive check.
fn unsatisfiable(model : Model, formula : Formula) -> Decision {
  if !atoms_in_domain(model, formula) {
    return Unknown(reason="the formula mentions an atom outside the domain")
  }
  let total = 1 << model.domain.length()
  let mut checked = 0
  for mask in 0..<total {
    if checked >= model.budget() {
      return Unknown(
        reason="the evaluation budget \{model.budget()} was exhausted after \{checked} assignments",
      )
    }
    checked += 1
    if eval_mask(model, formula, mask) {
      return Refuted(counterexample=assignment(model, mask))
    }
  }
  Proven(proof=proof(model, "exhaustive_enumeration", checked), witness=[])
}

///|
/// Satisfiability: `Proven` carries a witness; `Refuted` means the domain was
/// exhausted with no satisfying assignment.
pub fn satisfiable(model : Model, formula : Formula) -> Decision {
  if !atoms_in_domain(model, formula) {
    return Unknown(reason="the formula mentions an atom outside the domain")
  }
  let total = 1 << model.domain.length()
  let mut checked = 0
  for mask in 0..<total {
    if checked >= model.budget() {
      return Unknown(
        reason="the evaluation budget \{model.budget()} was exhausted after \{checked} assignments",
      )
    }
    checked += 1
    if eval_mask(model, formula, mask) {
      return Proven(
        proof=proof(model, "exhaustive_enumeration", checked),
        witness=assignment(model, mask),
      )
    }
  }
  Refuted(counterexample=[])
}

///|
/// Implication `premise => conclusion`: `Proven` means no counterexample
/// exists in the finite domain; `Refuted` carries one.
pub fn implies(
  model : Model,
  premise : Formula,
  conclusion : Formula,
) -> Decision {
  match satisfiable(model, And(premise, Not(conclusion))) {
    Proven(witness~, ..) => Refuted(counterexample=witness)
    Refuted(_) => {
      let checked = 1 << model.domain.length()
      Proven(proof=proof(model, "exhaustive_implication", checked), witness=[])
    }
    Unknown(reason~) => Unknown(reason~)
  }
}

///|
/// Equivalence: both implications must hold. A refuted side reports its
/// counterexample; an unknown side stays unknown.
pub fn equivalent(model : Model, left : Formula, right : Formula) -> Decision {
  match implies(model, left, right) {
    Refuted(counterexample~) => Refuted(counterexample~)
    Unknown(reason~) => Unknown(reason~)
    Proven(..) =>
      match implies(model, right, left) {
        Refuted(counterexample~) => Refuted(counterexample~)
        Unknown(reason~) => Unknown(reason~)
        Proven(proof~, ..) => Proven(proof~, witness=[])
      }
  }
}

///|
/// Contradiction: the formula has no satisfying assignment.
pub fn contradiction(model : Model, formula : Formula) -> Decision {
  match unsatisfiable(model, formula) {
    Proven(proof~, ..) => Proven(proof~, witness=[])
    Refuted(counterexample~) => Refuted(counterexample~)
    Unknown(reason~) => Unknown(reason~)
  }
}

///|
/// Tautology: the formula is true in every assignment.
pub fn tautology(model : Model, formula : Formula) -> Decision {
  match unsatisfiable(model, Not(formula)) {
    Proven(proof~, ..) => Proven(proof~, witness=[])
    Refuted(counterexample~) => Refuted(counterexample~)
    Unknown(reason~) => Unknown(reason~)
  }
}
