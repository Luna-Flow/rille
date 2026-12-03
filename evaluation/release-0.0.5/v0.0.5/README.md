# v0.0.5 validation

What the working tree promises, measured on the checked-in workloads so the
release has numbers instead of adjectives. The v0.0.4 baseline next door
(`../baseline/`) is the other half of the comparison. These numbers were
refreshed on the final tree; the raw logs of that run are in
[`logs/gate/`](logs/gate/SUMMARY).

Reproduce the measurements with:

```bash
moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx
```

(`mbtx <file>` does the same where that launcher is installed.) The script
needs no pinned worktree: it runs `moon run src/cmd/rille -- …` against the
checkout it is invoked from, so it measures the working tree. It reads only
`testdata/acceptance/repo` and `docs/examples/motivating`, writes datasets
into a temporary directory, and prints one JSON document
(`rille.validation/2`). That document is `measurements.json`, committed next
to this file. Nothing in it publishes, merges, tags or bumps a version.

## Environment

| Item | Value |
| --- | --- |
| Tree measured | `c27c840` plus the changes committed with these logs |
| Module version under test | `0.0.4` (not bumped) |
| Semantic model | `semantic-local/4` (0.0.4 datasets carry the older model; plans refuse to mix them) |
| `moonc` | `v1.0.0-rc1+3c0520448 (2026-11-26)` |
| `moon` | `0.1.20261126 (ccd306a 2026-11-26)` |
| Host | Darwin `arm64` |
| `moon fmt` | no source file changed |
| `moon check --target all` | exit 0 |
| `moon test --target native \| wasm-gc \| js \| wasm` | exit 0, 417/417 each |
| `moon info` | exit 0, no `.mbti` change |
| release build (`native`) | exit 0 |

## Surfaces

Byte counts are UTF-8 lengths of one complete response, newline included, the
same unit `--max-output-bytes` uses. The workload is the same source, target
(`native`), selection (package `semantics`), depth (1), profile (`evidence`)
and rules as before; what changed is the analysis itself (the corrected
semantic model and typed evidence subjects), so the sizes are not a pure
output-format comparison.

| Surface | Bytes | Exit | Previous measurement |
| --- | --- | --- | --- |
| `scan --profile evidence --format summary` (package `semantics`) | 2,068 | 0 | 1,449 |
| `inventory --format summary --package semantics` | 622 | 0 | 576 |
| `findings --format compact --limit 20` | 2,951 | 0 | 2,949 |
| `findings --group-by rule` | 415 | 0 | 415 |
| `findings --format compact --with-evidence --limit 20` | 10,066 | 0 | 10,182 |
| `inspect --view evidence --id <one candidate>` | 30,521 | 0 | 15,653 |
| `scan --profile evidence --format summary` (motivating example) | 1,848 | 0 | 1,361 |
| `coverage --limit 20` | 6,271 | 0 | new |
| `validate` | 157 | 0 | not measured |

The scan summary grew because its `coverage` object now accounts for the
recorded selection, discovery failures and declaration gaps, and states a
`complete_claim`. One full `inspect --view evidence` doubled because every
record now carries its typed subject (exact sites, scope and path) and the
local path facts are separate records. The bounded surfaces did not grow: the
compact shortlist with evidence for every candidate (10,066 bytes) is a third
of one full evidence inspection.

## Coverage of the fixture scan

8 selected, 8 complete, 0 partial, 0 failed, 0 not run; discovery listed every
directory, and `complete_claim` is `discovery_incomplete` because the fixture
module deliberately contains a file that does not parse (a declaration gap),
even though it lies outside the selected package.

## Obligation plans

Both candidates of the motivating example, each planned with the canonical
kind its rule takes (`remove_repeated_condition`).

| Candidate | Plan status | proven / refuted / unknown / missing | Rows | Bytes |
| --- | --- | --- | --- | --- |
| `repeated` | `incomplete` | 1 / 0 / 2 / 2 | `predicate_equivalence` proven over `all_sites`; `path_execution_preserved`, `evaluation_effects_preserved` missing; `value_stability_interval`, `evaluation_order_preserved` unknown | 7,065 |
| `state_changes` | `incomplete` | 0 / 0 / 3 / 2 | `predicate_equivalence` unknown: "at least one condition is outside the finitely supported Boolean subset or unresolved"; the refuted `same_reaching_definition` is listed as a `conservative_blocker` observation | 7,056 |

Previously the plans had six rows taken from whatever the dataset held, and
`state_changes` was `blocked` by a refuted `same_reaching_definition`; the
fixed seven-kind table now asks exactly the five rows of
`remove_repeated_condition`, and that refutation is a conservative blocker
reported beside the plan, not one of its rows. Both plans report
`transformation_correctness: unknown` and `certifies_transformation: false`.

A sweep of all seven kinds over every candidate of the three fixtures
(`testdata/acceptance/repo`, `testdata/acceptance/boolean`,
`docs/examples/motivating`): 38 plans (35 `incomplete`, 3 `blocked`, none
`obligations_met`), 39 kind/rule pairs refused, and no plan with a
`transformation_correctness` other than `unknown`
([`70-plan-sweep.stdout`](logs/gate/70-plan-sweep.stdout)).

## Ledger session

`ledger init` and one `annotate` over the fixture dataset; `ledger validate`
reports `source_bounds_verified: false` and
`manifest_paths_and_coordinate_shape_only` without `--module`, and `true` with
`source_text_bounds_against_stored_digests` with `--module
testdata/acceptance/repo`. Validating against another module's root fails
(`moon.mod differs from the dataset's source snapshot`).

## Final run (`logs/gate/`)

Each step has `.cmd`, `.stdout`, `.stderr` and `.status`; local paths are
replaced by `<repo>` and `<scratch>`.

- Toolchain gates: fmt, check, four test targets, info, release build,
  `version`, `help`, the harness.
- Real-CLI refusals: a declaration selector printed for `native` used with
  `--target js` (exit 2); an obligations response over its byte budget (2); a
  compact page with no fitting record (2); `--module` on `ledger query` (2);
  `ledger validate --module` with a foreign module root (4). `obligations
  --kind remove_unreachable_branch` without `--site` succeeds and reports the
  row `unknown` with `specific_site_required`.
- 0.0.4 compatibility: a dataset written by the released `ec895ad` binary
  validates (`ok: true`) and pages with this tree.
- Legacy surfaces: `graph` (json and text) and `audit` for
  `semantics::changed_state` and `alpha::same_name` are byte-identical between
  the 0.0.4 binary and this tree.

## Timing

Three warm runs each, release `native` build, on this repository's own module
(1,208 selected entries); no page-cache flush was possible, so there are no cold
runs ([`71-timing.stdout`](logs/gate/71-timing.stdout)):

| Workload | Seconds (3 runs) | Stdout bytes |
| --- | --- | --- |
| `scan --module . --profile evidence --format summary` | 0.693, 0.688, 0.700 | 3,161 |
| `findings --format compact --with-evidence --limit 50` | 0.045, 0.044, 0.044 | 49,239 |
| same, `--max-output-bytes 20000` | 0.044, 0.044, 0.044 | 19,686 |
| `validate` | 0.255, 0.254, 0.253 | 135 |

These are absolute times of one tree on one machine, not a comparison: no
speedup is claimed. The window-only page construction is measured by
artifact read counts in the tests, not by time.

## What is not measured

- **The pinned `moonbitlang/core@889712cf` workload and the external agent
  benchmark are `NOT_RUN`**: neither is available offline, exactly as recorded in the
  baseline. The checked-in fixtures and this repository are the measured
  workloads; no Core result is inferred from them.
- **No policy enforcement run**: `moonx --experimental-policy` is not available
  in this harness, so the policy files are documented, not exercised.
- **No symlink isolation test**: the file API used here has no canonicalize
  call, so path containment is component normalization plus host policy.
- **No paired benchmark and no cold-cache timing.**
