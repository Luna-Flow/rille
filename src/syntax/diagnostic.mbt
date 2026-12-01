// The parser's reports, in rille's terms. This package is the only one that
// imports `moonbitlang/parser`; nothing of the parser's types leaves it.

///|
/// A report of the parser: where, and what.
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  span : @source.Span
  message : String
}

///|
/// The span of a parser location. The parser counts lines from 1 and
/// characters as code points from the start of the file (`cnum`) and of the
/// line (`bol`).
fn span_of(path : String, loc : @basic.Location) -> @source.Span {
  {
    file: path,
    start_line: loc.start.lnum,
    start_col: loc.start.cnum - loc.start.bol + 1,
    end_line: loc.end.lnum,
    end_col: loc.end.cnum - loc.end.bol + 1,
  }
}

///|
/// Parses a file with `moonbitlang/parser` and returns its reports, in the
/// parser's order. An empty array means the file parsed cleanly.
pub fn diagnostics(file : @source.SourceFile) -> Array[Diagnostic] {
  let (_, reports) = @parser.parse_string(file.text, name=file.path)
  reports.map(report => {
    span: span_of(file.path, report.loc),
    message: report.msg,
  })
}
