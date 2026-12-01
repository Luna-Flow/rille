# render tutorial

| I want to | Use |
| --- | --- |
| read a graph in a terminal | `text_tree`, or `rille graph --format text` |
| compare the tests with a hand-drawn table | `test_list`, or `--format tests` |
| put a graph in a Markdown page | `mermaid`, or `--format mermaid` |
| draw a graph as SVG or PDF | `dot`, or `--format dot`, then Graphviz |

## Quick start

```bash
moon build --target native --release src/cmd/rille
R=_build/native/release/build/cmd/rille/rille.exe
$R graph --module ../floating/library --package interval --entry mul_interval_impl --depth 1 --format tests
```

prints the tests of the interval product in order:

```text
T1	if	src/interval/interval.mbt:947	a.is_empty() || b.is_empty()	mul_interval_impl
T2	if	src/interval/interval.mbt:757	a.is_common_interval() && b.is_common_interval()	multiplication_bounds
T3	if	src/interval/interval.mbt:762	a_nonnegative && b_nonnegative	multiplication_bounds
```

(first three lines, at floating f403bd66).

## Everyday tasks

### Draw an SVG

```bash
$R graph --module ../floating/library --package interval --entry mul_interval_impl --depth 2 --format dot > mul.dot
dot -Tsvg mul.dot -o mul.svg
```

### Render in a program

```moonbit
test "the tests of a hand-built graph" {
  let span : @source.Span = { file: "a.mbt", start_line: 3, start_col: 1, end_line: 3, end_col: 2 }
  let (b, root) = @graph.GraphBuilder::new(
    module_name="m", package_path="m", entry="f", depth=0, target="native",
    root=@graph.FnKey::new("m", "f"), span~,
  )
  ignore(b.add(root, Body, Guard(cond="n > 0"), span))
  inspect(@render.test_list(b.finish()), content="T1\tguard\ta.mbt:3\tn > 0\tf\n")
}
```

## Common pitfalls

- Texts are cut to one line of 80 characters in the list, the tree and the
  diagrams unless a renderer is given `cut=Full` (`--no-truncate`) or
  another `cut=Width(n)`; the JSON form has them in full.
- A deep graph of floating has hundreds of nodes; draw with `--depth 1` or
  `2`, or read `--format tests` first.

## Next steps

The [design](../design/render.md) says why the renderers are separate from
the model.
