# cmd/rille API

## Purpose

`cmd/rille` is the executable: it reads arguments and files, calls the
layers below and prints. It is the only package that does IO. It exports
nothing; this page documents its command line.

## Importing

The package is an executable and is not imported. It builds for every
target; on wasm it runs under `moonrun --policy` with read access to the
module (see the [tutorial](../../tutorial/cmd/rille.md)). Run it from a
checkout:

```bash
moon run src/cmd/rille -- help
```

## Command line

```text
rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text|tests] [--target T]
rille parse <dir>...
rille help
```

`graph` needs `--module` and `--entry`; `--package` defaults to the root
package, `--depth` to 1, `--format` to `json` and `--target` to `native`. An
unknown command or option, a missing value or a depth that is not a natural
number prints a message and the usage.

`parse` reads every `.mbt` file below the directories, parses each with
[`syntax`](../syntax.md), and prints one line per file with reports (the
number of reports and the first one) and then the totals:

```text
FAIL b.mbt: 2 report(s); first at 2:7: unexpected token
files 2 parsed 1 failed 1 (rate 50.0 %)
```

`graph` reads the module at `--module` (its `moon.mod`, and for each
package the resolver asks for, its `moon.pkg` and the code files the target
compiles), draws the entry with [`walk`](../walk.md) and prints the JSON
document of [`graph`](../graph.md), or with `--format` one of the
renderings of [`render`](../render.md): `text` (`text_tree`), `tests`
(`test_list`), `mermaid` or `dot`. Spans name files relative to the module
root (`src/interval/interval.mbt`).

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/cmd/rille"

// Values

// Errors

// Types and methods

// Type aliases

// Traits
```
<!-- generated-api-end -->
