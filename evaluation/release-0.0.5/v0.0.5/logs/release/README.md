# Release gate

One run of [`scripts/release.sh`](scripts/release.sh) on the
release-preparation commit, with `moon.mod` at `0.0.5`. `environment.txt`
names `412486b`, the commit as first made; on the release branch it is
`5932d89`, with the same tree, on top of `3fbcdd9` (PR #28, whose tree is
that of `56c323a`). The dirty paths were this directory, being written. It is the
[correctness closure gate](../closure/README.md) without the mutation runs,
plus the 0.0.4 comparison with the producer version normalized, the package
archive and the skill bundle. Each command keeps its `.cmd`, `.stdout`,
`.stderr` and `.status`. Machine paths are replaced by `<repo>`,
`<scratch>`, `<scratchpad>`, `<rille-0.0.4>`, `<core-checkout>` and
`<core-export>`.

```bash
sh evaluation/release-0.0.5/v0.0.5/logs/release/scripts/release.sh \
  <repo> <scratch> <rille-0.0.4 rille.exe> <core git checkout> <core 889712cf export> 56c323a
```

| Directory | What ran | Result |
| --- | --- | --- |
| [`gate/`](gate/SUMMARY) | the earlier gate script, unchanged | 511/511 on native, wasm-gc, js and wasm; every status as at the closure except steps `50` and `51` (below) |
| [`skill/`](skill/SUMMARY) | the procedure run without its mutant section | every status identical to the closure; fixtures 21/21 and verification 2/2 on each target |
| [`steps/`](steps/SUMMARY) | below | below |
| [`core/`](core/) | Core `889712cf` `builtin`, built at `56c323a` and at this commit | no difference |

`steps/`:

| Step | Result |
| --- | --- |
| `01`, `02` release builds | exit 0; digests in `03-release-digests.stdout` |
| `04`–`06` `version`, `--version`, wasm `version` | `rille 0.0.5 (commit unknown: not embedded: built from a source checkout)`; the publish workflow stamps the commit |
| `10` harness vs committed `measurements.json` | four surfaces differ by one byte (below) |
| `11` harness, three more runs | identical to each other |
| `20`, `21` runner, bash and zsh | every check passes |
| `30` documentation facts | all 32 hold |
| `31` documentation checker mutations | NOT_RUN here; CI runs them |
| `50` plan sweep | no plan certifies a transformation; no violation |
| `73`, `74` policy and symlink | statuses identical to the closure |
| `52`–`54` graph and audit against 0.0.4, producer version normalized | identical; each raw diff is the producer line only (2 lines) |
| `60`–`67` Core | same selected declarations, candidates, evidence and calls; `validate` ok; the 46 dropped entries still excluded |
| `70`–`74` `moon package --frozen` in this checkout | the archive picks up ignored local `_build` directories under `research/`; not what is published |
| `75`–`77` the same on a `git archive` of the commit, as the publish workflow checks out | 271 entries, 810,975 bytes, no build directory, cache or credential |
| `80` skill bundle in this checkout | counts ignored fixture `_build` directories; not what is published |
| `81` skill bundle on the `git archive` | 66 files, 202,853 bytes, under the 1 MiB limit |

Steps `50` and `51` of `gate/` compare the raw graph and audit output of the
0.0.4 binary and this build; they now differ in the producer line only,
because the version is `0.0.5`. Steps `52`–`54` repeat the comparison with
the version normalized and find no other difference.

The harness writes its datasets under `@fs.tmpdir`, whose name holds the
process id and a random number. `scan-summary`, `motivating-scan-summary`,
`models-scan-summary` and `validate` print that absolute path, and only
they differ, each by one byte: the path is one character shorter on this
run. `validate` prints a fixed document around the path (157 bytes then,
156 now). The committed `measurements.json` is a historical record and is
not regenerated.

The mutation runs (the documentation checker's 64 mutations, the identity
mutants and the seven fixture mutants) ran at the
[correctness closure](../closure/README.md); the code they mutate changed
since then only by the relation check in the obligation planner's evidence
set, which has its own regression. Not run: the full manual site build, the
registry smoke test (it needs `Luna-Flow/rille@0.0.5` published), and the
external agent benchmark (a paid experiment, not authorized).
