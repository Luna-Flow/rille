///|
// oracle: A (hand-written argument lists, as Node.js passes them)
test "node and the script are dropped" {
  inspect(
    program_args(["/usr/bin/node", "rille.js", "graph", "--module", "m"]).join(
      " ",
    ),
    content="graph --module m",
  )
  inspect(program_args(["/usr/bin/node"]).length(), content="0")
}
