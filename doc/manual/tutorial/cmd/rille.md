# cmd/rille tutorial

| I want to | Run |
| --- | --- |
| see the options | `rille help` |
| draw a decision graph | `rille graph --module <root> --package <path> --entry <name>` |
| check that a source tree parses | `rille parse <dir>...` |

## Quick start

```bash
moon run --target native src/cmd/rille -- help
```

## Everyday tasks

### Draw a decision graph

```bash
moon build --target native --release src/cmd/rille
_build/native/release/build/cmd/rille/rille.exe graph --module ../floating/library \
  --package binary --entry Binary::pown_ctx --depth 2 > pown.json
```

## Common pitfalls

- `--package` is the path below the module's source directory (`interval`
  for `library/src/interval` of a module whose `moon.mod` says
  `source = "src"`), not a full package name.

## Next steps

The [graph API](../../api/graph.md) describes what `rille graph` prints.
