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
using @frame {identity_atom, identity_list, parse_frame_int, type FrameReader}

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

///|
/// The framed atoms of one list tagged `tag`.
fn read_atoms(reader : FrameReader, tag : String) -> Array[String]? {
  let count = match reader.list(tag) {
    Some(count) => count
    None => return None
  }
  let out : Array[String] = []
  for _ in 0..<count {
    match reader.atom() {
      Some(text) => out.push(text)
      None => return None
    }
  }
  Some(out)
}

///|
/// One framed integer atom.
fn read_int(reader : FrameReader) -> Int32? {
  match reader.atom() {
    Some(text) => parse_frame_int(text)
    None => None
  }
}

///|
/// The framed binding list: each binding is a `binding/v1` list of exactly a
/// name and two ordinals.
fn read_bindings(reader : FrameReader) -> Array[BindingDescriptor]? {
  let count = match reader.list("bindings") {
    Some(count) => count
    None => return None
  }
  let out : Array[BindingDescriptor] = []
  for _ in 0..<count {
    match reader.list("binding/v1") {
      Some(3) => ()
      _ => return None
    }
    let name = match reader.atom() {
      Some(name) => name
      None => return None
    }
    let function_ordinal = match read_int(reader) {
      Some(n) => n
      None => return None
    }
    let binder_ordinal = match read_int(reader) {
      Some(n) => n
      None => return None
    }
    out.push(BindingDescriptor::new(name~, function_ordinal~, binder_ordinal~))
  }
  Some(out)
}

///|
/// Decodes the canonical text of an identity, the inverse of `text`.
///
/// The whole text must be one `model-identity/v1` list: a `program` with ten
/// fields or an `abstract` with seven, canonical numbers, nested assumption and
/// binding lists, and nothing after it. The identity is then rebuilt through
/// `Model::program` or `Model::synthetic`, so it obeys the same limits and
/// domain invariants as one the analyzer built, and its re-encoding must be
/// the input byte for byte: `parse(t) == Some(i)` implies `i.text() == t`.
pub fn ModelIdentity::parse(text : String) -> ModelIdentity? {
  let reader = FrameReader::new(text)
  let count = match reader.list("model-identity/v1") {
    Some(count) => count
    None => return None
  }
  let identity = match (reader.atom(), count) {
    (Some("program"), 10) => {
      let fields : Array[String] = []
      for _ in 0..<5 {
        match reader.atom() {
          Some(field) => fields.push(field)
          None => return None
        }
      }
      let max_variables = match read_int(reader) {
        Some(n) => n
        None => return None
      }
      let evaluation_budget = match read_int(reader) {
        Some(n) => n
        None => return None
      }
      let assumptions = match read_atoms(reader, "assumptions") {
        Some(items) => items
        None => return None
      }
      let binding_domain = match read_bindings(reader) {
        Some(items) => items
        None => return None
      }
      let model = Model::program(
        source_snapshot_id=fields[0],
        target=fields[1],
        declaration=fields[2],
        kind=fields[3],
        semantic_version=fields[4],
        assumptions~,
        binding_domain~,
        max_variables~,
        evaluation_budget~,
      ) catch {
        _ => return None
      }
      model.identity()
    }
    (Some("abstract"), 7) => {
      let namespace_name = match reader.atom() {
        Some(text) => text
        None => return None
      }
      let kind = match reader.atom() {
        Some(text) => text
        None => return None
      }
      let max_variables = match read_int(reader) {
        Some(n) => n
        None => return None
      }
      let evaluation_budget = match read_int(reader) {
        Some(n) => n
        None => return None
      }
      let assumptions = match read_atoms(reader, "assumptions") {
        Some(items) => items
        None => return None
      }
      let binding_domain = match read_bindings(reader) {
        Some(items) => items
        None => return None
      }
      Model::synthetic(
        namespace_name~,
        kind~,
        assumptions~,
        binding_domain~,
        max_variables~,
        evaluation_budget~,
      ).identity() catch {
        _ => return None
      }
    }
    _ => return None
  }
  if !reader.at_end() || identity.text() != text {
    return None
  }
  Some(identity)
}

///|
/// The declaration encoding of a program identity, `None` for an abstract one.
pub fn ModelIdentity::declaration(self : ModelIdentity) -> String? {
  match self {
    Program(declaration~, ..) => Some(declaration)
    Abstract(_) => None
  }
}

///|
/// The semantic model version of a program identity, `None` for an abstract
/// one.
pub fn ModelIdentity::semantic_version(self : ModelIdentity) -> String? {
  match self {
    Program(semantic_version~, ..) => Some(semantic_version)
    Abstract(_) => None
  }
}

///|
/// The variable names of the binding domain, in order.
pub fn ModelIdentity::binding_names(self : ModelIdentity) -> Array[String] {
  self.binding_domain().map(b => b.name)
}
