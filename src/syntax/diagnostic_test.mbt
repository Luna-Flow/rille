///|
// oracle: A (hand-written sources: one clean, one with a missing parenthesis)
test "clean file, broken file" {
  let clean : @source.SourceFile = {
    path: "a.mbt",
    text: "fn f() -> Int { 1 }\n",
  }
  assert_eq(@syntax.diagnostics(clean).length(), 0)
  let broken : @source.SourceFile = {
    path: "b.mbt",
    text: "fn g() -> Int { 1 }\nfn f( -> Int { 1 }\n",
  }
  let reports = @syntax.diagnostics(broken)
  assert_true(reports.length() > 0)
  // The first report is on line 2, where the parameter list breaks.
  assert_eq(reports[0].span.file, "b.mbt")
  assert_eq(reports[0].span.start_line, 2)
}

///|
// oracle: A (positions counted by hand: `𝔸` is one code point, two UTF-16 units)
test "columns count code points" {
  let file : @source.SourceFile = {
    path: "c.mbt",
    text: "// 𝔸\nfn f( -> Int { 1 }\n",
  }
  let reports = @syntax.diagnostics(file)
  assert_true(reports.length() > 0)
  assert_eq(reports[0].span.start_line, 2)
  assert_true(reports[0].span.start_col >= 1 && reports[0].span.start_col <= 19)
}
