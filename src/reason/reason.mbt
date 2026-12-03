// Finite Boolean reasoning with exhaustive enumeration. There is no SMT
// solver and no approximation: a formula outside the supported language is
// `Unknown`, never a Boolean atom. Every proof names its finite domain and
// the number of assignments checked.

///|
/// A Boolean variable in a finite domain.
#derive(Eq, Hash, Debug)
pub struct VarId {
  index : Int32
  name : String
  /// The semantic model that owns this variable.
  model : String
  /// The lexical binding this variable names.
  binding_function : Int32
  binding_ordinal : Int32
}

///|
pub fn VarId::new(
  index~ : Int32,
  name~ : String,
  model~ : String,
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
pub fn VarId::model(self : VarId) -> String {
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
/// A model: the finite domain, assumptions and evaluation budget. It is an
/// explicit part of every proof.
#derive(Eq, Debug)
pub struct Model {
  id : String
  kind : String
  /// Exact origin: source snapshot, target, declaration and configuration.
  origin : String
  /// The semantic-model configuration identity.
  configuration : String
  assumptions : Array[String]
  domain : Domain
  max_variables : Int32
  budget : Int32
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
/// Builds a model. The default maximum is 12 variables; the caller may pass
/// a smaller limit, never a larger one than the implementation supports.
pub fn Model::new(
  id~ : String,
  kind~ : String,
  origin~ : String,
  configuration~ : String,
  assumptions~ : Array[String],
  variable_names~ : Array[String],
  variable_bindings~ : Array[(Int32, Int32)]? = None,
  max_variables~ : Int32,
  budget~ : Int32,
) -> Model raise ReasonError {
  if max_variables < 1 || max_variables > 12 {
    raise InvalidDomain(
      message="max_variables must be in 1..12, got \{max_variables}",
    )
  }
  if variable_names.length() > max_variables {
    raise InvalidDomain(
      message="\{variable_names.length()} variables exceed the limit \{max_variables}",
    )
  }
  if budget < 1 {
    raise InvalidDomain(message="the evaluation budget must be positive")
  }
  let variables : Array[VarId] = []
  for i in 0..<variable_names.length() {
    let name = variable_names[i]
    if name == "" {
      raise InvalidDomain(message="a variable name is empty")
    }
    if variables.iter().any(v => v.name == name) {
      raise InvalidDomain(message="duplicate variable \{name}")
    }
    let (binding_function, binding_ordinal) = match variable_bindings {
      Some(bindings) if i < bindings.length() => bindings[i]
      _ => (-1, i)
    }
    variables.push(
      VarId::new(
        index=i,
        name~,
        model=id + "|" + origin + "|" + configuration,
        binding_function~,
        binding_ordinal~,
      ),
    )
  }
  {
    id,
    kind,
    origin,
    configuration,
    assumptions: assumptions.copy(),
    domain: { variables, },
    max_variables,
    budget,
  }
}

///|
pub fn Model::id(self : Model) -> String {
  self.id
}

///|
pub fn Model::kind(self : Model) -> String {
  self.kind
}

///|
pub fn Model::assumptions(self : Model) -> Array[String] {
  self.assumptions.copy()
}

///|
pub fn Model::domain(self : Model) -> Domain {
  self.domain
}

///|
pub fn Model::budget(self : Model) -> Int32 {
  self.budget
}

///|
/// Rejects combining two models with different domains or assumptions.
pub fn Model::compatible(self : Model, other : Model) -> Unit raise ReasonError {
  if self.id != other.id {
    raise IncompatibleModels(message="the model ids differ")
  }
  if self.origin != other.origin {
    raise IncompatibleModels(message="the model origins differ")
  }
  if self.configuration != other.configuration {
    raise IncompatibleModels(message="the model configurations differ")
  }
  if self.domain != other.domain {
    raise IncompatibleModels(message="the finite domains differ")
  }
  if self.assumptions != other.assumptions {
    raise IncompatibleModels(message="the assumptions differ")
  }
}

///|
pub fn Model::origin(self : Model) -> String {
  self.origin
}

///|
pub fn Model::configuration(self : Model) -> String {
  self.configuration
}

///|
pub fn Model::identity(self : Model) -> String {
  self.id + "|" + self.origin + "|" + self.configuration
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
    model: model.id,
    assumptions: model.assumptions.copy(),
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
    if checked >= model.budget {
      return Unknown(
        reason="the evaluation budget \{model.budget} was exhausted after \{checked} assignments",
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
    if checked >= model.budget {
      return Unknown(
        reason="the evaluation budget \{model.budget} was exhausted after \{checked} assignments",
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
