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
    module_name="m", package_path="m", entry="f", depth=0,
    root=@graph.FnKey::new("m", "f"), span~,
  )
  let test_if = b.add(root, Body, If(cond="x > 0"), { ..span, start_line: 2 })
  ignore(b.add(test_if, Then, Return(value=Some("1")), { ..span, start_line: 2 }))
  b.finish()
}
```

## Text

### `text_tree`

```mbti
pub fn text_tree(@graph.Graph) -> String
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
pub fn test_list(@graph.Graph) -> String
```

The tests only, one per line, tab-separated: number, kind, `file:line`,
text, and the function the test is in. It is the list a hand-drawn table of
tests gives, and what the oracle comparison reads.

```moonbit
test "test list" {
  inspect(@render.test_list(small_graph()), content="T1\tif\ta.mbt:2\tx > 0\tf\n")
}
```

### `one_line`

```mbti
pub fn one_line(String, limit? : Int) -> String
```

Source text on one line: runs of white space become one space, and the text
is cut after `limit` characters (default 80) with `...`.

## Diagrams

### `mermaid`

```mbti
pub fn mermaid(@graph.Graph) -> String
```

A Mermaid `flowchart TD`. Nodes are `n0`, `n1`, ... in pre-order; tests are
rhombi, exits stadiums, function bodies rounded boxes, other nodes boxes;
edges are labelled with their kind. `"`, `<`, `>` and `#` in labels are
written as Mermaid entities.

### `dot`

```mbti
pub fn dot(@graph.Graph) -> String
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
}

// Values
pub fn dot(@graph.Graph) -> String

pub fn mermaid(@graph.Graph) -> String

pub fn one_line(String, limit? : Int32) -> String

pub fn test_list(@graph.Graph) -> String

pub fn text_tree(@graph.Graph) -> String

// Errors

// Types and methods

// Type aliases

// Traits
```
<!-- generated-api-end -->
