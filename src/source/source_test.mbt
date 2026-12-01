///|
// oracle: A (hand-written position text)
test "start text" {
  let span : @source.Span = {
    file: "src/a.mbt",
    start_line: 12,
    start_col: 3,
    end_line: 14,
    end_col: 1,
  }
  inspect(span.start_text(), content="src/a.mbt:12:3")
}
