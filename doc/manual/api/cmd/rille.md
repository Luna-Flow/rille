# cmd/rille API

## Purpose

`cmd/rille` is the executable: it reads arguments and files, calls the
layers below and prints. It is the only package that does IO. It exports
nothing; this page documents its command line.

## Importing

The package is an executable and is not imported. Run it from a checkout:

```bash
moon run src/cmd/rille -- help
```

## Command line

```text
rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text] [--target T]
rille parse <dir>...
rille help
```

`graph` needs `--module` and `--entry`; `--package` defaults to the root
package, `--depth` to 1, `--format` to `json` and `--target` to `native`. An
unknown command or option, a missing value or a depth that is not a natural
number prints a message and the usage. In this version the commands are
parsed and echoed; drawing and parsing come with the next layers.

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
