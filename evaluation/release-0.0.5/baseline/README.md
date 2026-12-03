# v0.0.4 baseline

What the released analyzer does before v0.0.5 changes anything, captured so
every later claim has a number to compare against.

Reproduce with:

```bash
mbtx evaluation/release-0.0.5/baseline/run_baseline.mbtx
```

The script needs the pinned worktree `scratch/baseline-worktree` at the release
commit (git-ignored; create it with
`git worktree add scratch/baseline-worktree ec895ad6bb55c3d5c84123c029438fcb691907b6`).
It writes `measurements.json` (committed, machine-readable) and the raw
stdout/stderr of every command to `scratch/s0/logs/` (not committed). Nothing
in it writes to the source tree, and no command publishes, merges or tags.

## What was measured

| Item | Value |
| --- | --- |
| Released commit under test | `ec895ad6bb55c3d5c84123c029438fcb691907b6` (`v0.0.4`) |
| `moonc` | `v1.0.0-rc1+3c0520448 (2026-11-26)` |
| `moon` | `0.1.20261126 (ccd306a 2026-11-26)` |
| Host | `arm64` |
| `moon fmt` | no file changed |
| `moon check --target all` | exit 0 |
| `moon test --target native` | exit 0, 255/255 tests |
| `moon test --target wasm-gc` | exit 0, 255/255 tests |
| `moon test --target js` | exit 0, 255/255 tests |
| `moon test --target wasm` | exit 0, 255/255 tests |
| `moon build --target native --release src/cmd/rille` | exit 0 |
| `pkg.generated.mbti` | unchanged by `moon check`; the committed files are the interface baseline |

`moon info` is not a command this harness may start, so the interface baseline
is the committed `pkg.generated.mbti` set plus the empty `git diff` after
`moon check`, which regenerates those files.

## Structural baseline of the checked-in acceptance fixture

`testdata/acceptance/repo`, package `semantics`, target `native`.

| Query | Bytes | Records |
| --- | --- | --- |
| `graph --format json` (`alpha::same_name`) | 1,460 | one graph document |
| `inventory` | 16,962 | full `rille.inventory/1` |
| `scan --package semantics` (structural) | 17,218 | `rille.scan/1` |
| `scan --profile evidence --out <db>` stdout | 16,321 | `rille.scan/1` with the whole manifest (11,283 B of it) |
| `findings --limit 20` | 2,024 | 3 candidates |
| `inspect --view summary` (one candidate) | 3,391 | full candidate record |
| `inspect --view evidence` (same candidate) | 15,653 | 9 evidence records |
| `validate` | — | exit 0, no error |

Evidence of the first candidate
`cand-98432c18678186f435884cb6433bf33250881dd77a305f82bf3bb263344f65a7`
(`structural/repeated_condition_text`, `changed_state`): 9 records,
`same_condition_text` proven, `same_lexical_bindings` proven,
`same_reaching_definition` refuted, `value_stability` unknown,
`same_region_kind` proven, `region_compatibility` unknown,
`same_runtime_value` unknown, `predicate_equivalence` unknown (necessary),
`unsupported_semantics` unknown. One necessary obligation is unknown, so
`obligation_status` is `unknown` and the rewrite stays blocked.

## The failure modes the contract names, reproduced

| Failure mode | Measurement |
| --- | --- |
| `scan --out` prints the full manifest | 16,321 B stdout for a 3-candidate scope; 11,283 B of it is the manifest |
| repeated packages and files in `findings` | 3 candidate entries carry 2 repeated package strings and 2 repeated file strings; only 1 distinct package and 1 distinct file exist |
| a source span needs `inspect` | 3 of 3 findings have no `first_site`; the 2,024 B page carries no line at all, and `inspect --view summary` costs 3,391 B for one span |
| a large inspect response | 15,653 B for 9 evidence records of one candidate |
| unbounded scan output without `--out` | `scan --package dataset --profile evidence` on this repository is 1,011,649 B for 217 entries and 36 candidates |

The 127-inspect-call workload from the agent interview is `NOT_RUN`: the
archived run is not part of this checkout, so the count is quoted, not
re-measured.

## Self repository

The released analyzer on its own `dataset` package (217 entries, 36
deduplicated candidates, all `unknown`): 1,011,649 B for the evidence scan
document and 685,437 B for the full inventory. `module_commit` is `null` with
the reason `reading .../.git is denied`, because this harness denies the
analyzer's `.git` reads; a run under a policy that allows them reports the
commit instead.

## Not run

- `moonbitlang/core` at `889712cf97cfe61ab970e15668c03102e0e92b2b` (tree
  `7ac46564…`, package `builtin`, target `native`): the pinned tree is not
  available offline, so the 1,234/1,320-entry, 86-failure reference workload is
  `NOT_RUN`, not passed.
- The RACB-003 cloud runs (17/21 delivered, 7/7 verified, token counts) and the
  agent interview: quoted from the contract, not reproducible here.
