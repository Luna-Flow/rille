# render API

## Purpose

`render` prints a decision graph: an indented text tree, the list of its
tests, a Mermaid flowchart and Graphviz DOT. Each renderer is a pure
function from a `@graph.Graph` to a `String`; the JSON form is in
[`graph`](graph.md). All of them number the tests `T1`, `T2`, ... in the
order the flow meets them.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/render",
}
```

The examples use this graph of `fn f(x) { if x > 0 { return 1 } ... }`:

```moonbit
fn small_graph() -> @graph.Graph raise @graph.GraphError {
  let span : @source.Span = { file: "a.mbt", start_line: 1, start_col: 1, end_line: 1, end_col: 2 }
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m", package_path="m", entry="f", depth=0, target="native",
    root=@graph.FnKey::new("m", "f"), span~,
  )
  let test_if = b.add(root, Body, If(cond="x > 0"), { ..span, start_line: 2 })
  ignore(b.add(test_if, Then, Return(value=Some("1")), { ..span, start_line: 2 }))
  b.finish()
}
```

## Text

### `Cut`, `default_width`

```mbti
pub(all) enum Cut {
  Width(Int)
  Full
}
pub let default_width : Int
```

Each renderer puts a source text on one line and cuts it as its `cut`
says: `Width(n)` after `n` characters with `...`, `Full` not at all. A
renderer's `cut` is `Width(default_width)` (80) unless given. The cut
belongs to the presentation: the JSON form of [`graph`](graph.md) never
cuts.

```moonbit
test "cut" {
  inspect(@render.test_list(small_graph(), cut=Width(3)), content="T1\tif\ta.mbt:2\tx >...\tf\n")
  inspect(@render.test_list(small_graph(), cut=Full), content="T1\tif\ta.mbt:2\tx > 0\tf\n")
}
```

### The producer line

Each renderer takes an optional `producer`. With one, the first line of the
output is a comment of the format that holds `Producer::summary` (the tool,
its version and commit, the module and its commit, the package, entry,
depth and target): `# ` in `text_tree` and `test_list`, `%% ` in `mermaid`,
`// ` in `dot`. The rest of the output is the same as without it. The
executable always passes one.

### `text_tree`

```mbti
pub fn text_tree(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String
```

One node per line, indented by depth. A child is prefixed by the kind of its
edge unless that is `body`; a call says what became of it (`-> key`,
`back edge to key`, `not followed (depth): key`, `local name`, `unresolved:
reason`, and `[target condition of file unknown]` when marked); each line
ends with the node's line, a function's with its `file:line:col`.

```moonbit
test "text tree" {
  inspect(
    @render.text_tree(small_graph()),
    content=(
      #|fn f  [a.mbt:1:1]
      #|  T1 if x > 0  :2
      #|    then: return 1  :2
      #|
    ),
  )
}
```

### `test_list`

```mbti
pub fn test_list(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String
```

The tests only, one per line, tab-separated: number, kind, `file:line`,
text, and the function the test is in. It is the list a hand-drawn table of
tests gives, and what the oracle comparison reads.

```moonbit
test "test list" {
  inspect(@render.test_list(small_graph()), content="T1\tif\ta.mbt:2\tx > 0\tf\n")
}
```

## Diagrams

### `mermaid`

```mbti
pub fn mermaid(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String
```

A Mermaid `flowchart TD`. Nodes are `n0`, `n1`, ... in pre-order; tests are
rhombi, exits stadiums, function bodies rounded boxes, other nodes boxes;
edges are labelled with their kind. `"`, `<`, `>` and `#` in labels are
written as Mermaid entities.

### `dot`

```mbti
pub fn dot(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String
```

A Graphviz `digraph`. Nodes are `n0`, `n1`, ... in pre-order; tests are
diamonds, exits ellipses, function bodies rounded boxes and unresolved calls
dashed boxes; edges are labelled with their kind.

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/render"

import {
  "Luna-Flow/rille/graph",
  "moonbitlang/core/debug",
}

// Values
pub let default_width : Int32

pub fn dot(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String

pub fn mermaid(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String

pub fn test_list(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String

pub fn text_tree(@graph.Graph, producer? : @graph.Producer, cut? : Cut) -> String

// Errors

// Types and methods
#derive(Eq, @debug.Debug)
pub(all) enum Cut {
  Width(Int32)
  Full
}

// Type aliases

// Traits
```
<!-- generated-api-end -->
