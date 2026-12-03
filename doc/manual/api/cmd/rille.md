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

The released `0.0.4` and the unreleased v0.0.5 working tree differ. This is
the working tree's `rille help`; the commands and options marked below are
not in the published `0.0.4`:

```text
rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text|tests]
            [--target T] [--width N | --no-truncate]
            [--fold] [--hide NAMES]
rille inventory --module <root> [--target T]
                [--format full|summary] [--package <path>...]
rille scan --module <root> [--package <path>...] [--file <path>...]
           [--entry <name>...] [--declaration-id ID...]
           [--depth N] [--target T]
           [--profile structural|evidence]
           [--findings selected|reachable] [--out <dir>]
           [--format full|summary]
rille findings --db <dir> [--rule R] [--package P] [--file F]
                [--limit N] [--cursor C] [--max-output-bytes B]
                [--format full|compact] [--with-evidence]
                [--group-by rule]
rille validate --db <dir>
rille inspect --db <dir> --id <id> [--id <id>...]
              [--view summary|evidence|graph]
              [--max-nodes N] [--max-output-bytes B]
rille obligations --db <dir> --id <id> --kind <kind> [--site S]
                  [--max-output-bytes B]
rille coverage --db <dir> [--status complete|partial|failed|not_run]
               [--group-by package|reason|declaration-kind|status]
               [--limit N] [--cursor C] [--max-output-bytes B]
rille ledger init --db <dir> --out <ledger>
rille ledger annotate --db <dir> --ledger <dir> --id <id>
                      --state unexamined|investigating|deferred|examined
                      [--note <text>]
rille ledger claim --db <dir> --ledger <dir> --input <file>
rille ledger record --db <dir> --ledger <dir> --input <file>
rille ledger decide --db <dir> --ledger <dir> --input <file>
rille ledger query --db <dir> --ledger <dir> [--state S] [--kind K]
                   [--id I] [--limit N] [--cursor C]
                   [--max-output-bytes B]
rille ledger validate --db <dir> --ledger <dir> [--module <root>]
rille parse <dir>...
rille audit --module <root> --package <path> --entry <name>
            [--entry <name>...] [--depth N] [--target T]
rille version
rille help
```

Not in `0.0.4`: `inventory --format`/`--package`, `scan --declaration-id` and
`--format`, `findings --format`/`--with-evidence`/`--group-by`, repeated
`inspect --id`, and the `obligations`, `coverage` and `ledger` commands. Run
them from a checkout (`moon run src/cmd/rille -- <command>`) or a pinned local
build until v0.0.5 is published.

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
`rille.scan/1` document, or writes a `rille.analysis/2` dataset when `--out`
is given. `findings` and `inspect` are bounded read-only queries over that
dataset; a cursor is valid only for the snapshot and filters that produced
it. See the [workflow tutorial](../../tutorial/workflow.md).

In the v0.0.5 working tree, `inventory --package` needs `--format summary`,
`scan --format summary` needs `--out`, and `findings --with-evidence` needs
`--format compact` (it then reads the listed candidates' evidence files;
compact and plain pages without evidence read metadata only). `obligations`
prints a `rille.obligations/1` checklist for one candidate and one rewrite
kind and never certifies a transformation; `coverage` pages entry traces
(`rille.coverage/1`) or per-group counts (`rille.coverage-groups/1`); `ledger`
keeps an investigation ledger next to a dataset and never writes the dataset.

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
