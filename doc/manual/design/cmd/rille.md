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
