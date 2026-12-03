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
rille inventory --module <root> [--target T]
rille scan --module <root> [--package P...] [--file F...] [--entry E...]
           [--profile structural|evidence] [--findings selected|reachable]
           [--depth N] [--target T] [--out DIR]
rille findings --db DIR [--rule R] [--package P] [--file F]
                [--limit N] [--cursor C] [--max-output-bytes B]
rille inspect --db DIR --id ID [--view summary|evidence|graph]
              [--max-nodes N] [--max-output-bytes B]
rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text|tests] [--target T]
            [--width N | --no-truncate]
rille parse <dir>...
rille version
rille help
```

`graph` needs `--module` and `--entry`; `--package` defaults to the root
package, `--depth` to 1, `--format` to `json` and `--target` to `native`.
The human formats cut texts at 80 characters; `--width N` (N > 0) cuts at
N and `--no-truncate` keeps them whole; JSON is never cut. `help` describes
each format. An entry given as a bare `name` that no function has, while
methods `T::name` exist, fails with status 5 and names them: `no
definition of `add_ctx` in .../binary; did you mean `Binary::add_ctx`?`. An
unknown command or option, a missing value or a depth that is not a natural
number prints a message and the usage.

`inventory` prints one `rille.inventory/1` document; `scan` prints one
`rille.scan/1` document, or writes a `rille.analysis/1` dataset when `--out`
is given. `findings` and `inspect` are bounded read-only queries over that
dataset; a cursor is valid only for the snapshot and filters that produced
it. See the [workflow tutorial](../../tutorial/workflow.md).

The exit status says which kind of failure stopped a run; a failure prints
`rille: <message>` first:

| Status | Meaning |
| --- | --- |
| 0 | success (also `help` and `version`) |
| 1 | a defect of rille itself |
| 2 | usage error: unknown command or option, missing value, bad `--depth`, `--format` or `--width`, ambiguous/unknown selector, stale cursor |
| 3 | a file or directory the command needs cannot be read: missing, or denied by a sandbox policy (`moon.mod`, the entry package's `moon.pkg`, a directory or file of `rille parse`) |
| 4 | a `moon.mod` or `moon.pkg` does not parse or lacks its `name`, or `rille parse` found files with parser reports (the report is printed, then the status) |
| 5 | the entry cannot be drawn: no definition, two or more, an `extern` stub |

A package other than the entry's that cannot be read does not fail the run:
calls into it stay unresolved (`outside_module`).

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

Every output of `graph` names what produced it: the JSON document has a
`producer` object (see [`Producer`](../graph.md#producer)), and the other
formats start with one comment line (`#` in `text` and `tests`, `%%` in
`mermaid`, `//` in `dot`):

```text
# rille 0.0.4 (commit unknown: not embedded: built from a source checkout); module Luna-Flow/floating (commit a3e2f0b2...); package Luna-Flow/floating/binary; entry Binary::div_ctx; depth 1; target native
```

`version` (also `--version`) prints `rille <version> (commit <hash>)`; a
build from a source checkout has no commit embedded and says `commit
unknown: not embedded: built from a source checkout`. The module's commit
is the `HEAD` of the git checkout at the module root or above it, read from
git's files; when no `.git` can be read (none, or a sandbox policy that
does not allow it) the output says so instead.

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
