// Cutting source text by parser positions. The parser counts characters as
// code points; `String` offsets are UTF-16 units.

///|
priv struct Text {
  file : @source.SourceFile
  /// UTF-16 offset of each code point, and of the end.
  offsets : Array[Int32]
}

///|
fn Text::new(file : @source.SourceFile) -> Text {
  let offsets = []
  let mut offset = 0
  for c in file.text {
    offsets.push(offset)
    offset += if c.to_int() > 0xFFFF { 2 } else { 1 }
  }
  offsets.push(offset)
  { file, offsets, }
}

///|
/// The text between two code-point offsets; empty if they are out of order.
fn Text::slice(self : Text, start : Int32, end : Int32) -> String {
  let n = self.offsets.length() - 1
  let s = self.offsets[start.clamp(min=0, max=n)]
  let e = self.offsets[end.clamp(min=0, max=n)]
  if e <= s {
    ""
  } else {
    self.file.text.clamped_view(start=s, end=e).to_owned()
  }
}

///|
fn Text::of(self : Text, loc : @basic.Location) -> String {
  self.slice(loc.start.cnum, loc.end.cnum)
}

///|
fn Text::span(self : Text, loc : @basic.Location) -> @source.Span {
  span_of(self.file.path, loc)
}
