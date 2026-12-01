// Source files and positions in them: the vocabulary shared by every layer.

///|
/// A source file: its path as it appears in spans, and its text.
#derive(Eq, Debug)
pub(all) struct SourceFile {
  path : String
  text : String
}

///|
/// A range of source text: the file, and the line and column of the first
/// character and of the character after the last. Lines and columns start
/// at 1; columns count Unicode code points.
#derive(Eq, Hash, Debug)
pub(all) struct Span {
  file : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}

///|
/// `file:line:col` of the start, the form editors and terminals link to.
pub fn Span::start_text(self : Span) -> String {
  "\{self.file}:\{self.start_line}:\{self.start_col}"
}
