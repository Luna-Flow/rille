# rille

This manual documents the unreleased version `v0.1.0` of `Luna-Flow/rille`.

## Overview

`rille` draws the decision graph of a MoonBit function from its source: the
tests the function makes, its early exits and its calls, in the order the
flow meets them, each with the text as written and its position. Calls into
functions of the same module are followed to a depth limit. The graph is a
JSON document with stable ids, and the same graph can be printed as Mermaid,
Graphviz DOT or a plain text tree.

The tool reads syntax only. It never guesses: a call it cannot resolve from
what is written stays in the graph, marked unresolved, with the reason.

## Install

`rille` is used from a checkout:

```bash
git clone https://github.com/Luna-Flow/rille
cd rille
moon run src/cmd/rille -- help
```

The module needs the MoonBit toolchain with `moonc` 1.0.0-rc1 or later.

## Layers

| Layer | Package | Responsibility |
| --- | --- | --- |
| Vocabulary | `source` | `SourceFile`, `Span` |
| Syntax | `syntax` | the only importer of `moonbitlang/parser`; diagnostics in rille's terms |
| Model | `graph` | node and edge kinds, `FnKey`, `SiteId`, `NodeId`, `Graph`, `GraphBuilder`, JSON form |
| Edge | `cmd/rille` | arguments, files, printing |

The later layers of v0 are `resolve` (names to definitions, unresolved as a
value), `walk` (syntax view to graph through `GraphBuilder`) and `render`
(Mermaid, DOT and text). Dependencies point downward: `graph` and `syntax` depend on `source`
only, and nothing in the core reads a file or prints.

## Pages

| Package | Tutorial | API | Design |
| --- | --- | --- | --- |
| `source`: files and spans | [tutorial](tutorial/source.md) | [API](api/source.md) | [design](design/source.md) |
| `syntax`: the parser, behind rille's own values | [tutorial](tutorial/syntax.md) | [API](api/syntax.md) | [design](design/syntax.md) |
| `graph`: the decision graph and its JSON form | [tutorial](tutorial/graph.md) | [API](api/graph.md) | [design](design/graph.md) |
| `cmd/rille`: the command line | [tutorial](tutorial/cmd/rille.md) | [API](api/cmd/rille.md) | [design](design/cmd/rille.md) |

## Exported items

- `source`: `SourceFile`, `Span`
- `syntax`: `Diagnostic`, `diagnostics`
- `graph`: `FnKey`, `SiteId`, `NodeId`, `NodeKind`, `EdgeKind`,
  `Resolution`, `Unresolved`, `Node`, `Edge`, `Graph`, `GraphBuilder`,
  `GraphError`, `schema_version`

## Where to read next

- To read a graph in a program: the [graph tutorial](tutorial/graph.md).
- To see how ids are made and which invariants hold: the
  [graph design](design/graph.md).
- To run the tool: the [command line](tutorial/cmd/rille.md).

## Validation

```bash
moon check --target all
moon test
```

`just ready` runs these together with formatting, `moon info` and coverage.
