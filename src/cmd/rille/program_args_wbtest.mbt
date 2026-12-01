///|
// oracle: A (hand-written argument lists)
test "the program name is dropped" {
  inspect(
    program_args(["rille", "graph", "--module", "m"]).join(" "),
    content="graph --module m",
  )
  inspect(program_args([]).length(), content="0")
}
