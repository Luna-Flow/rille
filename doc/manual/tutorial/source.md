# source tutorial

`source` holds two plain values. You meet them when you read a graph: every
node of a [graph](../api/graph.md) has a `Span`, and every renderer prints
`Span::start_text` or the start line.

| I want to | Use |
| --- | --- |
| hand a file to the parser | `SourceFile` |
| print where a node is | `Span::start_text` |
| compare positions | the fields of `Span` |

## Quick start

```moonbit
test "a file and a span" {
  let file : @source.SourceFile = { path: "src/a.mbt", text: "fn f() -> Int { 1 }\n" }
  let span : @source.Span = { file: file.path, start_line: 1, start_col: 1, end_line: 1, end_col: 20 }
  inspect(span.start_text(), content="src/a.mbt:1:1")
}
```

## Common pitfalls

- Columns count code points, not UTF-16 units: a line with `𝔸` before the
  node has one column for it, while `String::length` counts two.
- The path of a `SourceFile` is what spans print; the command line gives the
  path relative to the module root (`src/interval/interval.mbt`).

## Next steps

The [graph API](../api/graph.md) uses `Span` on every node.
