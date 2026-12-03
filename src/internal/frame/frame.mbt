// Shared encoding helpers of rille's own packages: the length-framed identity
// atoms every identity digest is built from, the lenient JSON field readers
// that stored-record views use, and the overflow-checked cursor offset.

///|
/// A framed atom: the UTF-8 byte length of `text`, a colon and `text`.
pub fn identity_atom(text : String) -> String {
  @utf8.encode(text).length().to_string() + ":" + text
}

///|
/// A tagged, framed list: the tag atom, the element-count atom and the
/// concatenated (already framed) items.
pub fn identity_list(tag : String, items : Array[String]) -> String {
  let body = StringBuilder()
  for item in items {
    body.write_string(item)
  }
  identity_atom(tag) +
  identity_atom(items.length().to_string()) +
  body.to_string()
}

///|
/// The value of `key` when `json` is an object holding it.
pub fn json_field(json : Json, key : String) -> Json? {
  match json {
    Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
/// The string value of `key`, or `None` when it is absent or not a string.
pub fn json_string_field(json : Json, key : String) -> String? {
  match json_field(json, key) {
    Some(Json::String(text)) => Some(text)
    _ => None
  }
}

///|
/// The array value of `key`, or an empty array when it is absent or not an
/// array.
pub fn json_array_field(json : Json, key : String) -> Array[Json] {
  match json_field(json, key) {
    Some(Json::Array(items)) => items
    _ => []
  }
}

///|
/// A cursor offset: unsigned decimal digits that fit in `Int32`. An offset too
/// large for `Int32` is invalid, never a wrapped negative position.
pub fn parse_cursor_offset(text : StringView) -> Int32? {
  if text.length() == 0 || text.length() > 10 {
    return None
  }
  let mut value = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    let digit = c.to_int() - '0'.to_int()
    if value > (2147483647 - digit) / 10 {
      return None
    }
    value = value * 10 + digit
  }
  Some(value)
}
