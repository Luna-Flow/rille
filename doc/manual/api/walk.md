# walk API

## Purpose

`walk` draws the decision graph of a function: it folds `syntax`'s view of
the body into a `@graph.Graph` through `@graph.GraphBuilder`, resolving calls
with `resolve` and following them to a depth limit.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/walk",
}
```

## Drawing

### `draw`

```mbti
pub fn draw(@resolve.Workspace, package_path~ : String, entry~ : String, depth~ : Int) -> @graph.Graph raise DrawError
```

`draw(workspace, package_path~, entry~, depth~)` draws the function `entry`
(`name` or `Type::name`) of the package `package_path` (a full path) and
expands resolved calls up to `depth` levels below it. A call resolved to a
definition in a file of unknown target condition, or ambiguous with one,
carries `target = Unknown(file~)`. Same input, same graph.

```moonbit
test "draw a function" {
  let text = "fn f(x : Int) -> Int { if x > 0 { g(x) } else { 0 } }\nfn g(x : Int) -> Int { x }\n"
  let ws : @resolve.Workspace = {
    module_name: "m",
    target: "native",
    load: path => if path == "m" {
      Some({ path, files: [{ path: "a.mbt", text }], imports: Map([]), unknown_target_files: [] })
    } else {
      None
    },
  }
  let graph = @walk.draw(ws, package_path="m", entry="f", depth=1)
  inspect(graph.tests().map(n => n.span.start_text()).join(" "), content="a.mbt:1:24")
  assert_true(graph.nodes().any(n => n.kind is Call(resolution=Expanded(_), ..)))
}
```

### `DrawError`

```mbti
pub suberror DrawError {
  Entry(@graph.Unresolved, candidates~ : Array[@graph.FnKey])
  ExternEntry(@graph.FnKey)
  Build(@graph.GraphError)
}
```

`Entry`: the entry could not be resolved (no definition, two or more, or a
package outside the module). When no function has the name, `candidates`
are the package's methods of that name (`T::name`), sorted, and its text
asks `did you mean `T::name`?`; none is chosen. `ExternEntry`: the entry has no body. `Build`:
the builder refused a node, which would be a defect of the walk.

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/walk"

import {
  "Luna-Flow/rille/graph",
  "Luna-Flow/rille/resolve",
}

// Values
pub fn draw(@resolve.Workspace, package_path~ : String, entry~ : String, depth~ : Int32) -> @graph.Graph raise DrawError

// Errors
pub suberror DrawError {
  Entry(@graph.Unresolved, candidates~ : Array[@graph.FnKey])
  ExternEntry(@graph.FnKey)
  Build(@graph.GraphError)
}
pub impl Show for DrawError

// Types and methods

// Type aliases

// Traits
```
<!-- generated-api-end -->
