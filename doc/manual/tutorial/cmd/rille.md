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

The rows above work with the published `0.0.4`. The unreleased v0.0.5 working
tree adds the following; run them from a checkout or a pinned local build, not
from the registry:

| I want to (v0.0.5 working tree) | Run |
| --- | --- |
| count a package before scanning it | `rille inventory --module <root> --package P --format summary` |
| write a dataset and print a bounded summary | `rille scan --module <root> --package P --profile evidence --out <dir> --format summary` |
| size the candidate families | `rille findings --db <dir> --group-by rule` |
| page candidates with their first exact site | `rille findings --db <dir> --format compact --limit 10` |
| add bounded evidence summaries to that page | `rille findings --db <dir> --format compact --with-evidence --limit 10` |
| list what one rewrite would have to prove | `rille obligations --db <dir> --id <candidate> --kind remove_repeated_condition` |
| page what the scan did not complete | `rille coverage --db <dir> --status failed --limit 10` |
| keep an investigation ledger | `rille ledger init --db <dir> --out <ledger>` |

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
