# rille

`rille` draws the decision graph of a MoonBit function: every test the
function makes (`if`, `guard`, `match` arm and guard, loop condition), every
early exit (`return`, `raise`, `abort`, `panic`) and every call, in the order
the flow meets them, each with its text as written and its `file:line:col`.
Calls that resolve to a function of the same module are followed into the
callee, up to a depth limit. It reads the source only (the official
[`moonbitlang/parser`](https://github.com/moonbitlang/parser)); it has no
type information.

It is written in MoonBit and serves the feedback loop of
[floating](https://github.com/Luna-Flow/floating), where route reviews start
from decision graphs that are drawn by hand today.

Status: v0 under construction. This version draws graphs (`rille graph`,
as JSON, a text tree, a test list, Mermaid or DOT) and checks parse rates
(`rille parse`).

## Layers

| Layer | Package | Responsibility |
| --- | --- | --- |
| Vocabulary | `source` | `SourceFile`, `Span` |
| Syntax | `syntax` | the only importer of `moonbitlang/parser`: diagnostics and rille's view of a file |
| Configuration | `config` | `moon.mod` and `moon.pkg`: module name, imports, target files |
| Model | `graph` | node and edge kinds, `FnKey`, `SiteId`, `NodeId`, `Graph`, `GraphBuilder`, JSON form |
| Resolution | `resolve` | names to definitions; unresolved as a value with its reason |
| Walk | `walk` | the view of a body to a graph, through `GraphBuilder` |
| Rendering | `render` | text tree, test list, Mermaid and DOT, from the graph alone |
| Edge | `cmd/rille` | arguments, files, printing |

Dependencies point downward: `source` depends on nothing; `syntax`,
`config` and `graph` on `source` at most; `resolve` on `syntax` and
`graph`; `walk` on `resolve`; `render` on `graph`; only `cmd/rille` reads files or
prints.

## Command line

```text
rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text|tests] [--target T]
rille parse <dir>...
rille help
```

Run it from a checkout with `moon run --target native src/cmd/rille -- <arguments>`
(the executable reads files and is built for the native target only; `moon run`
without `--target` builds for wasm).

## Roadmap

v0 draws the static graph; v0.1 adds a partition table from coverage, v0.2 a
cost per node from instruction counts, and v0.3 equivalence-preserving
rewriting with e-graphs. Node sites are stable so that these can attach data
to nodes.

## Development

```text
just fmt          # format
just check        # type-check the default target
just check-all    # type-check every target
just test         # run the tests
just info         # regenerate pkg.generated.mbti
just ready        # format, check all targets, regenerate interfaces, test with coverage
```

The manual starts at [`doc/manual/index.md`](doc/manual/index.md).
See [CONTRIBUTING.md](CONTRIBUTING.md) for code style, testing, documentation
and commit conventions.

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
