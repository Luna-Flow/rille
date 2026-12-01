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

Status: v0 under construction. This version has the graph model and its
JSON form; the parser layer, the walker and the renderers follow.

## Layers

| Layer | Package | Responsibility |
| --- | --- | --- |
| Vocabulary | `source` | `SourceFile`, `Span` |
| Model | `graph` | node and edge kinds, `FnKey`, `SiteId`, `NodeId`, `Graph`, `GraphBuilder`, JSON form |
| Edge | `cmd/rille` | arguments, files, printing |

The later layers of v0 are `syntax` (the only package that imports
`moonbitlang/parser`; it turns the parser's tree into rille's own view with
spans), `resolve` (names to definitions, unresolved as a value), `walk`
(syntax view to graph through `GraphBuilder`) and `render` (Mermaid, DOT and
text). Dependencies point downward: `graph` and `syntax` depend on `source`
only, and nothing in the core reads a file or prints.

## Command line

```text
rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text] [--target T]
rille parse <dir>...
rille help
```

Run it from a checkout with `moon run src/cmd/rille -- <arguments>`.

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
