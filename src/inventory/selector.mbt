// The exact, copyable selector of one declaration in one source snapshot and
// target. Unlike `DeclarationId::canonical`, which is display text and cannot
// tell a path holding ` ` or `:` from a delimiter, the selector is framed:
// every field is a length-prefixed UTF-8 atom, so it decodes without any
// delimiter guessing, and it names the snapshot and target it was printed for.

///|
/// The prefix every declaration selector starts with.
pub let declaration_selector_prefix : String = "rille.declaration/1:"

///|
/// A decoded declaration selector.
#derive(Eq, Debug)
pub struct DeclarationSelector {
  source_snapshot : String
  target : String
  declaration : DeclarationId
}

///|
pub fn DeclarationSelector::source_snapshot(
  self : DeclarationSelector,
) -> String {
  self.source_snapshot
}

///|
pub fn DeclarationSelector::target(self : DeclarationSelector) -> String {
  self.target
}

///|
pub fn DeclarationSelector::declaration(
  self : DeclarationSelector,
) -> DeclarationId {
  self.declaration
}

///|
/// The selector of this declaration in the snapshot `source_snapshot` read for
/// `target`.
pub fn DeclarationId::selector(
  self : DeclarationId,
  source_snapshot~ : String,
  target~ : String,
) -> String {
  let body = StringBuilder()
  for
    field in [
      source_snapshot,
      target,
      self.package_path,
      self.file,
      self.kind.name(),
      self.owner,
      self.name,
      self.start_line.to_string(),
      self.start_col.to_string(),
    ] {
    body.write_string(identity_atom(field))
  }
  declaration_selector_prefix + body.to_string()
}

///|
/// Whether `text` claims to be a framed selector (it may still be malformed).
pub fn is_declaration_selector(text : String) -> Bool {
  text.has_prefix(declaration_selector_prefix)
}

///|
/// Splits the framed atoms of a selector body. Every length is canonical
/// decimal (no sign, no leading zero) and counts UTF-8 bytes; the atoms must
/// cover the body exactly.
fn selector_atoms(body : String) -> Result[Array[String], String] {
  let bytes = @utf8.encode(body)
  let atoms : Array[String] = []
  let mut i = 0
  while i < bytes.length() {
    let start = i
    let mut length = 0
    while i < bytes.length() && bytes[i] != b':' {
      let b = bytes[i]
      if b < b'0' || b > b'9' {
        return Err("an atom length is not a decimal number")
      }
      if i - start >= 9 {
        return Err("an atom length is too long")
      }
      length = length * 10 + (b.to_int() - b'0'.to_int())
      i += 1
    }
    if i >= bytes.length() || i == start {
      return Err("an atom has no length")
    }
    if i - start > 1 && bytes[start] == b'0' {
      return Err("an atom length has a leading zero")
    }
    i += 1
    if i + length > bytes.length() {
      return Err("an atom is shorter than its length")
    }
    let text = @utf8.decode(bytes[i:i + length]) catch {
      _ => return Err("an atom is not UTF-8")
    }
    atoms.push(text)
    i += length
  }
  Ok(atoms)
}

///|
fn selector_index(text : String, what : String) -> Result[Int32, String] {
  match parse_declaration_index(text) {
    Ok(value) if value.to_string() == text => Ok(value)
    _ => Err("the \{what} `\{text}` is not a canonical integer")
  }
}

///|
/// Decodes a framed selector. Anything that does not re-encode to exactly the
/// same text is refused, so a near-miss can never select another declaration.
pub fn parse_declaration_selector(
  text : String,
) -> Result[DeclarationSelector, String] {
  if !is_declaration_selector(text) {
    return Err("a selector starts with `\{declaration_selector_prefix}`")
  }
  let body = text
    .clamped_view(start=declaration_selector_prefix.length())
    .to_owned()
  let atoms = match selector_atoms(body) {
    Ok(atoms) => atoms
    Err(reason) => return Err(reason)
  }
  guard atoms
    is [
      source_snapshot,
      target,
      package_path,
      file,
      kind_text,
      owner,
      name,
      line_text,
      col_text,
    ] else {
    return Err("a selector has 9 atoms, not \{atoms.length()}")
  }
  let kind = match kind_text {
    "fn" => Free
    "method" => Inherent
    "impl" => TraitImpl
    other => return Err("unknown declaration kind `\{other}`")
  }
  let start_line = match selector_index(line_text, "line") {
    Ok(value) if value >= 1 => value
    Ok(_) => return Err("the line is not positive")
    Err(reason) => return Err(reason)
  }
  let start_col = match selector_index(col_text, "column") {
    Ok(value) => value
    Err(reason) => return Err(reason)
  }
  if source_snapshot == "" || target == "" || file == "" || name == "" {
    return Err("a selector names no snapshot, target, file or name")
  }
  if kind == Free && owner != "" {
    return Err("a free function has no owner")
  }
  if kind != Free && owner == "" {
    return Err("a method or impl names its owner")
  }
  let declaration = DeclarationId::new(
    package_path~,
    file~,
    kind~,
    owner~,
    name~,
    start_line~,
    start_col~,
  )
  if declaration.selector(source_snapshot~, target~) != text {
    return Err("the selector does not round-trip")
  }
  Ok({ source_snapshot, target, declaration, })
}
