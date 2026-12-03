# v0.0.5 validation

What the working tree promises, measured on the checked-in workloads so the
release has numbers instead of adjectives. The v0.0.4 baseline next door
(`../baseline/`) is the other half of the comparison.

Reproduce with:

```bash
mbtx evaluation/release-0.0.5/v0.0.5/run_validation.mbtx
```

The script needs no pinned worktree: it runs `moon run src/cmd/rille -- …`
against the checkout it is invoked from, so it measures the working tree. It
reads only `testdata/acceptance/repo` and `docs/examples/motivating`, writes
datasets into a temporary directory, and prints one JSON document. The printed
document is `measurements.json`, committed next to this file. Nothing in it
publishes, merges, tags or bumps a version.

## Environment

| Item | Value |
| --- | --- |
| Module version under test | `0.0.4` (not bumped; see below) |
| `moonc` | `v1.0.0-rc1+3c0520448 (2026-11-26)` |
| `moon` | `0.1.20261126 (ccd306a 2026-11-26)` |
| Host | `arm64` |
| `moon fmt` | no file changed |
| `moon check --target all` | exit 0 |
| `moon test --target wasm-gc \| native \| js \| wasm` | exit 0, 353/353 each |

The version is deliberately still `0.0.4`. Every gate ran and passed; the bump
belongs to whoever cuts the release, and this branch does not merge, tag,
publish or bump.

## Surfaces

Byte counts are UTF-8 lengths of one complete response, newline included, the
same unit `--max-output-bytes` uses.

| Surface | Bytes | Exit |
| --- | --- | --- |
| `scan --profile evidence --format summary` (package `semantics`) | 1,449 | 0 |
| `inventory --format summary --package semantics` | 576 | 0 |
| `findings --format compact --limit 20` | 2,949 | 0 |
| `findings --group-by rule` | 415 | 0 |
| `findings --format compact --with-evidence --limit 20` | 10,182 | 0 |
| `inspect --view evidence --id <one candidate>` | 15,653 | 0 |
| `scan --profile evidence --format summary` (motivating example) | 1,361 | 0 |

The three bounded surfaces replace the same data at a fraction of the cost: one
`inspect --view evidence` is 15,653 bytes for a single candidate, while the
whole grouped overview is 415 bytes and the whole compact shortlist with
evidence is 10,182 bytes for every candidate.

## Obligation plans

Both candidates of the motivating example, each planned with the kind its rule
takes.

| Candidate | Rule | Plan status | proven / refuted / unknown / missing | Bytes |
| --- | --- | --- | --- | --- |
| `repeated` | `structural/repeated_condition_text` | `incomplete` | 5 / 0 / 1 / 0 | 4,442 |
| `state_changes` | `structural/repeated_condition_text` | `blocked` | 2 / 1 / 3 / 0 | 4,456 |

Both plans report `certifies_transformation: false`. `repeated` is incomplete
because `same_runtime_value` is not computed in this release; `state_changes`
is blocked because `same_reaching_definition` is refuted, which is the
RACB-002 anti-rewrite result unchanged.

## What is not measured

- **The pinned `moonbitlang/core@889712cf` workload is `NOT_RUN`**: it is not
  available offline, exactly as recorded in the baseline. The checked-in
  fixtures and this repository are the measured workloads.
- **No policy enforcement run**: `moonx --experimental-policy` is not available
  in this harness, so the policy files are documented, not exercised.
- **No symlink isolation test**: the file API used here has no canonicalize
  call, so a symlinked dataset or ledger path is refused by component
  normalization only; that gap is stated in the ledger rules.
- **No paired benchmark**: no surface here claims a speedup, and the byte
  counts are not a timing claim.
- **`moon info` is not a command this harness may start**; the interface
  baseline is the committed `pkg.generated.mbti` set with a clean `git diff`
  after `moon check`.
