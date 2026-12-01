///|
// oracle: A (hand-counted cuts)
test "one line" {
  inspect(one_line("  a\n   b\t c  ", Width(80)), content="a b c")
  inspect(one_line("abcdef", Width(3)), content="abc...")
  inspect(one_line("abc", Width(3)), content="abc")
  inspect(one_line("", Width(80)), content="")
  inspect(one_line("abc  def\n ghi", Full), content="abc def ghi")
}
