// The canonical identity encoding of a target condition.
//
// The encoding is length-framed and tagged: an atom is its UTF-8 byte length,
// a colon and its bytes; a list is its tag, its element count and the
// concatenated items. Two conditions have equal encodings only when their
// trees are equal, and no encoding depends on `Show` or on a map order.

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
/// The canonical encoding of a target condition, used by source identity.
/// `none` (no condition), a named target and the three combinators are
/// distinct tags, and an empty combinator keeps its arity, so `Not([])` and
/// `All([])` never encode alike.
pub fn TargetCondition::encode(self : TargetCondition) -> String {
  match self {
    Target(name) =>
      identity_list("condition/v1", [
        identity_atom("target"),
        identity_atom(name),
      ])
    Not(conditions) =>
      identity_list("condition/v1", [
        identity_atom("not"),
        TargetCondition::encode_all(conditions),
      ])
    All(conditions) =>
      identity_list("condition/v1", [
        identity_atom("all"),
        TargetCondition::encode_all(conditions),
      ])
    Any(conditions) =>
      identity_list("condition/v1", [
        identity_atom("any"),
        TargetCondition::encode_all(conditions),
      ])
  }
}

///|
fn TargetCondition::encode_all(conditions : Array[TargetCondition]) -> String {
  identity_list("conditions/v1", conditions.map(TargetCondition::encode))
}
