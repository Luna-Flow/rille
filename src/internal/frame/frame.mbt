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

///|
/// A strict reader of framed atoms and lists, the inverse of `identity_atom`
/// and `identity_list`. It reads the UTF-8 bytes of one text from the front;
/// every method returns `None` on anything that is not exactly a frame, and
/// `at_end` says whether the whole text was consumed.
pub struct FrameReader {
  priv bytes : Bytes
  priv mut pos : Int32
}

///|
pub fn FrameReader::new(text : String) -> FrameReader {
  { bytes: @utf8.encode(text), pos: 0, }
}

///|
/// Whether every byte was consumed.
pub fn FrameReader::at_end(self : FrameReader) -> Bool {
  self.pos == self.bytes.length()
}

///|
/// The next atom: a canonical decimal byte length (no sign, no leading zero),
/// a colon and exactly that many bytes of well-formed UTF-8.
pub fn FrameReader::atom(self : FrameReader) -> String? {
  let bytes = self.bytes
  let mut pos = self.pos
  let start = pos
  let mut len = 0
  while pos < bytes.length() && bytes[pos] >= b'0' && bytes[pos] <= b'9' {
    // Nine digits always fit in Int32.
    if pos - start >= 9 {
      return None
    }
    len = len * 10 + (bytes[pos].to_int() - '0'.to_int())
    pos += 1
  }
  let digits = pos - start
  if digits == 0 || (digits > 1 && bytes[start] == b'0') {
    return None
  }
  if pos >= bytes.length() || bytes[pos] != b':' {
    return None
  }
  pos += 1
  if len > bytes.length() - pos {
    return None
  }
  let text = @utf8.decode(bytes[pos:pos + len]) catch { _ => return None }
  self.pos = pos + len
  Some(text)
}

///|
/// The header of a list tagged `tag`: the tag atom and the element count. The
/// caller reads exactly that many elements.
pub fn FrameReader::list(self : FrameReader, tag : String) -> Int32? {
  match self.atom() {
    Some(text) if text == tag => ()
    _ => return None
  }
  match self.atom() {
    Some(count) => parse_frame_int(count).filter(n => n >= 0)
    None => None
  }
}

///|
/// A canonical decimal `Int32` as `to_string` writes it: an optional `-`, no
/// leading zero, no `-0`, and no overflow.
pub fn parse_frame_int(text : String) -> Int32? {
  let view = text[:]
  let (negative, digits) = if view.length() > 0 && view[0] == '-' {
    (true, view.clamped_view(start=1))
  } else {
    (false, view)
  }
  if digits.length() == 0 || digits.length() > 10 {
    return None
  }
  if digits.length() > 1 && digits[0] == '0' {
    return None
  }
  // Accumulate negatively so that the minimum `Int32` is representable.
  let mut value = 0
  for c in digits {
    if c < '0' || c > '9' {
      return None
    }
    let digit = c.to_int() - '0'.to_int()
    if value < (-2147483648 + digit) / 10 {
      return None
    }
    value = value * 10 - digit
  }
  if negative {
    if value == 0 {
      None
    } else {
      Some(value)
    }
  } else if value == -2147483648 {
    None
  } else {
    Some(-value)
  }
}
