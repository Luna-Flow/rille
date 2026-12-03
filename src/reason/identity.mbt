// The identity of a model, owned by `reason` and independent of the analyzer.
//
// A program model names exactly what produced it: source snapshot, target, an
// exact declaration encoding supplied by `semantic`, the semantic model
// version and its limits, its assumptions and its ordered binding domain. An
// abstract model names an explicit synthetic namespace instead. Structural
// equality is the authority; the canonical text exists so proofs and records
// can quote an identity and so two records can be compared by a reader.
//
// Nothing here depends on `semantic`, `dataset` or the parser, and no field is
// display-only: two identities are equal only when every component is.

///|
/// One binding of a model's finite domain. The ordinals are part of the
/// identity: two bindings with one name are different bindings.
#derive(Eq, Debug)
pub struct BindingDescriptor {
  name : String
  function_ordinal : Int32
  binder_ordinal : Int32
}

///|
pub fn BindingDescriptor::new(
  name~ : String,
  function_ordinal~ : Int32,
  binder_ordinal~ : Int32,
) -> BindingDescriptor {
  { name, function_ordinal, binder_ordinal, }
}

///|
pub fn BindingDescriptor::name(self : BindingDescriptor) -> String {
  self.name
}

///|
pub fn BindingDescriptor::binding(self : BindingDescriptor) -> (Int32, Int32) {
  (self.function_ordinal, self.binder_ordinal)
}

///|
/// The identity of a model, structural in every component.
#derive(Eq, Debug)
pub(all) enum ModelIdentity {
  /// A model of a concrete program function: the exact analysis inputs.
  Program(
    source_snapshot_id~ : String,
    target~ : String,
    /// The exact declaration encoding, owned by `semantic`.
    declaration~ : String,
    kind~ : String,
    semantic_version~ : String,
    max_variables~ : Int32,
    evaluation_budget~ : Int32,
    assumptions~ : Array[String],
    binding_domain~ : Array[BindingDescriptor],
  )
  /// An explicitly synthetic model, used only for abstract reasoning.
  Abstract(
    namespace_name~ : String,
    kind~ : String,
    max_variables~ : Int32,
    evaluation_budget~ : Int32,
    assumptions~ : Array[String],
    binding_domain~ : Array[BindingDescriptor],
  )
}

///|
/// The maximum number of Boolean variables any model may have.
pub let max_supported_variables : Int32 = 12

///|
fn identity_atom(text : String) -> String {
  @utf8.encode(text).length().to_string() + ":" + text
}

///|
fn identity_list(tag : String, items : Array[String]) -> String {
  let body = StringBuilder()
  for item in items {
    body.write_string(item)
  }
  identity_atom(tag) +
  identity_atom(items.length().to_string()) +
  body.to_string()
}

///|
fn encode_binding(binding : BindingDescriptor) -> String {
  identity_list("binding/v1", [
    identity_atom(binding.name),
    identity_atom(binding.function_ordinal.to_string()),
    identity_atom(binding.binder_ordinal.to_string()),
  ])
}

///|
/// The canonical text of an identity. Two equal identities have equal text;
/// the text is for quoting, never a substitute for the structure.
pub fn ModelIdentity::text(self : ModelIdentity) -> String {
  match self {
    Program(
      source_snapshot_id~,
      target~,
      declaration~,
      kind~,
      semantic_version~,
      max_variables~,
      evaluation_budget~,
      assumptions~,
      binding_domain~,
    ) =>
      identity_list("model-identity/v1", [
        identity_atom("program"),
        identity_atom(source_snapshot_id),
        identity_atom(target),
        identity_atom(declaration),
        identity_atom(kind),
        identity_atom(semantic_version),
        identity_atom(max_variables.to_string()),
        identity_atom(evaluation_budget.to_string()),
        identity_list("assumptions", assumptions.map(identity_atom)),
        identity_list("bindings", binding_domain.map(encode_binding)),
      ])
    Abstract(
      namespace_name~,
      kind~,
      max_variables~,
      evaluation_budget~,
      assumptions~,
      binding_domain~,
    ) =>
      identity_list("model-identity/v1", [
        identity_atom("abstract"),
        identity_atom(namespace_name),
        identity_atom(kind),
        identity_atom(max_variables.to_string()),
        identity_atom(evaluation_budget.to_string()),
        identity_list("assumptions", assumptions.map(identity_atom)),
        identity_list("bindings", binding_domain.map(encode_binding)),
      ])
  }
}

///|
/// The binding domain of an identity.
pub fn ModelIdentity::binding_domain(
  self : ModelIdentity,
) -> Array[BindingDescriptor] {
  match self {
    Program(binding_domain~, ..) | Abstract(binding_domain~, ..) =>
      binding_domain.copy()
  }
}

///|
/// The assumptions of an identity.
pub fn ModelIdentity::assumptions(self : ModelIdentity) -> Array[String] {
  match self {
    Program(assumptions~, ..) | Abstract(assumptions~, ..) => assumptions.copy()
  }
}

///|
pub fn ModelIdentity::max_variables(self : ModelIdentity) -> Int32 {
  match self {
    Program(max_variables~, ..) | Abstract(max_variables~, ..) => max_variables
  }
}

///|
pub fn ModelIdentity::evaluation_budget(self : ModelIdentity) -> Int32 {
  match self {
    Program(evaluation_budget~, ..) | Abstract(evaluation_budget~, ..) =>
      evaluation_budget
  }
}

///|
pub fn ModelIdentity::kind(self : ModelIdentity) -> String {
  match self {
    Program(kind~, ..) | Abstract(kind~, ..) => kind
  }
}

///|
/// The identity of a program model, when it is one.
pub fn ModelIdentity::program_inputs(
  self : ModelIdentity,
) -> (String, String, String)? {
  match self {
    Program(source_snapshot_id~, target~, declaration~, ..) =>
      Some((source_snapshot_id, target, declaration))
    Abstract(_) => None
  }
}
