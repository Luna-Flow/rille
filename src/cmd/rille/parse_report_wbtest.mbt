///|
// oracle: A (hand-written reports and report text)
test "report with a failure" {
  let span : @source.Span = {
    file: "b.mbt",
    start_line: 2,
    start_col: 7,
    end_line: 2,
    end_col: 9,
  }
  inspect(
    parse_report([
      ("a.mbt", []),
      (
        "b.mbt",
        [{ span, message: "unexpected token", }, { span, message: "x", }],
      ),
    ]),
    content=(
      #|FAIL b.mbt: 2 report(s); first at 2:7: unexpected token
      #|files 2 parsed 1 failed 1 (rate 50.0 %)
    ),
  )
}

///|
// oracle: A
test "report of nothing" {
  inspect(parse_report([]), content="files 0 parsed 0 failed 0 (rate n/a %)")
}
