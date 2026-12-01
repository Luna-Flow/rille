# walk tutorial

| I want to | Use |
| --- | --- |
| draw a function's decision graph | `draw(workspace, package_path~, entry~, depth~)` |
| list its tests in order | `graph.tests()` |
| see which calls were followed | `Call(resolution=Expanded(_), ..)` nodes |
| draw from the command line | `rille graph --module <root> --package <path> --entry <name>` |

## Quick start

```moonbit
test "the tests of a function" {
  let text = "fn sign(x : Int) -> Int {\n  guard x != 0 else { return 0 }\n  if x > 0 { 1 } else { -1 }\n}\n"
  let ws : @resolve.Workspace = {
    module_name: "m",
    target: "native",
    load: path => if path == "m" {
      Some({ path, files: [{ path: "a.mbt", text }], imports: Map([]), unknown_target_files: [] })
    } else {
      None
    },
  }
  let graph = @walk.draw(ws, package_path="m", entry="sign", depth=0)
  inspect(
    graph.tests().map(n => "\{n.kind.name()}@\{n.span.start_line}").join(" "),
    content="guard@2 if@3",
  )
}
```

## Everyday tasks

### Draw a function of floating

```bash
moon build --target native --release src/cmd/rille
_build/native/release/build/cmd/rille/rille.exe graph --module ../floating/library \
  --package interval --entry mul_interval_impl --depth 2
```

prints the JSON document.

## Common pitfalls

- `--depth 0` draws the entry's own body only; every call is
  `depth_limit` or unresolved.
- A callee expanded at two calls appears twice, with two ids and one site.

## Next steps

The [design](../design/walk.md) lists what becomes a node and the order of
nodes.
