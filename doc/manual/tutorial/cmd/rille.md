# cmd/rille tutorial

| I want to | Run |
| --- | --- |
| see the options | `rille help` |
| list the module for a target | `rille inventory --module <root>` |
| scan a repository, package, file or function | `rille scan --module <root> [--package P] [--file F] [--entry E]` |
| query stored candidates | `rille findings --db <dir> --limit 20` |
| read one candidate's evidence | `rille inspect --db <dir> --id <candidate>` |
| draw a decision graph | `rille graph --module <root> --package <path> --entry <name>` |
| check that a source tree parses | `rille parse <dir>...` |

## Quick start

```bash
moon run src/cmd/rille -- help
```

## Everyday tasks

### Draw a decision graph

```bash
moon build --target native --release src/cmd/rille
_build/native/release/build/cmd/rille/rille.exe graph --module ../floating/library \
  --package binary --entry Binary::pown_ctx --depth 2 > pown.json
```

### Inventory, scan and inspect

```bash
rille inventory --module ../floating/library --target native
rille scan --module ../floating/library --package interval \
  --profile evidence --out analysis/interval
rille findings --db analysis/interval --limit 10
rille inspect --db analysis/interval --id cand-... --view evidence
```

A scan writes only with an explicit `--out`; a WASM policy must allow writing
that directory. Without `--out`, the scan is stdout-only.

### Run sandboxed on wasm

```bash
moon build --target wasm --release src/cmd/rille
echo '{ "fs": { "read": ["../floating/library"] } }' > policy.json
moonrun --policy policy.json _build/wasm/release/build/cmd/rille/rille.wasm \
  graph --module ../floating/library --package interval --entry mul_interval_impl --format tests
```

Relative paths in the policy are resolved against the policy file. Without
read access to the module, rille prints `cannot read <root>/moon.mod` and
names the policy as the cause.

### Cite what produced a graph

```bash
moon run src/cmd/rille -- version
```

prints `rille <version> (commit ...)`. Every graph starts with the same
information and the commit of the module it read: the `producer` object in
JSON, the first comment line in the other formats. To let a sandboxed run
read the module's commit, the policy must also allow reading the
checkout's `.git` (for a worktree, its `.git` file and the main
repository's `.git`).

## Common pitfalls

- `--package` is the path below the module's source directory (`interval`
  for `library/src/interval` of a module whose `moon.mod` says
  `source = "src"`), not a full package name.

## Next steps

The [graph API](../../api/graph.md) describes what `rille graph` prints.
