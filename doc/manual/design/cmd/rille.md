# cmd/rille design

## Design goal

Keep every effect at the edge. The executable turns arguments into a
command, reads the files the command needs, calls the pure layers and
prints their result; nothing below it reads a file or prints.

## Design decisions

### Arguments are parsed without IO

`parse_args` is a private, pure function from the argument list to a command
or a message, tested in `args_wbtest.mbt`. The command type and the usage
text are private too: they are not part of any library interface.

### One status per kind of failure

An agent that calls rille reads the exit status before the text. `run` is
the whole command as a function from the arguments to the text to print or a
`CliError`; each kind of `CliError` has one status (usage 2, unreadable 3,
invalid configuration or sources 4, entry 5, defect 1), and `main` only
prints and exits. The tests in `run_wbtest.mbt` run `run` against fixture
modules in `testdata/cli` on every target; the statuses of the real process
were checked on native, js (Node.js) and wasm under `moonrun --policy`.

## Boundaries

The executable reads files through `moonbitlang/x/fs`, which has an
implementation for every backend: it builds and runs on native, wasm,
wasm-gc and js, and its tests run on each. On the linear-memory wasm backend
it runs under `moonrun --policy` (and, once published, `moonx
--experimental-policy`), which denies every host access the policy does not
name; rille needs read access to the module and nothing else. Node.js passes
its own path and the script's before the arguments, so the js build drops
two leading arguments and the others one (`program_args_js.mbt`,
`program_args.mbt`).
