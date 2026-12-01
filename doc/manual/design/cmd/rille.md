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

The executable reads files through `moonbitlang/x/fs` and is built for the
native target only (`supported_targets = "native"`), so its tests run with
`moon test --target native`.
