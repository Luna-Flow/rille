///|
// oracle: A (hand-counted cuts)
test "one line" {
  inspect(one_line("  a\n   b\t c  "), content="a b c")
  inspect(one_line("abcdef", limit=3), content="abc...")
  inspect(one_line("abc", limit=3), content="abc")
  inspect(one_line(""), content="")
}
