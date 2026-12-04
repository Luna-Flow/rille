# v0.0.5 validation

What the working tree promises, measured on the checked-in workloads so the
release has numbers instead of adjectives. The v0.0.4 baseline next door
(`../baseline/`) is the other half of the comparison. These numbers were
refreshed on the final tree; the raw logs of that run are in
[`logs/gate/`](logs/gate/SUMMARY). The last gate, run after the final
review fixes, repeats that run and the procedure run and adds the identity
and documentation controls: [`logs/final/`](logs/final/README.md). The
correctness closure after it reran that gate with more identity controls and
a Core before/after comparison: [`logs/closure/`](logs/closure/README.md).
The harness output of both is identical to `measurements.json`.

Reproduce the measurements with:

```bash
moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx
```

(`mbtx <file>` does the same where that launcher is installed.) The script
needs no pinned worktree: it runs `moon run src/cmd/rille -- …` against the
checkout it is invoked from, so it measures the working tree. It reads only
`testdata/acceptance/repo`, `doc/examples/motivating` and
`testdata/acceptance/models`, writes datasets
into a temporary directory, and prints one JSON document
(`rille.validation/2`). That document is `measurements.json`, committed next
to this file. Nothing in it publishes, merges, tags or bumps a version.

## Environment

| Item | Value |
| --- | --- |
| Tree measured | `4dbe1ee` plus the changes committed with these logs |
| Module version under test | `0.0.4` (not bumped) |
| Semantic model | `semantic-local/4` (0.0.4 datasets carry the older model; plans refuse to mix them) |
| `moonc` | `v1.0.0-rc1+3c0520448 (2026-11-26)` |
| `moon` | `0.1.20261126 (ccd306a 2026-11-26)` |
| Host | Darwin `arm64` |
| `moon fmt` | no source file changed |
| `moon check --target all` | exit 0 |
| `moon test --target native \| wasm-gc \| js \| wasm` | exit 0, 458/458 each |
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
| `findings --format compact --with-evidence --limit 20` | 11,752 | 0 | 10,066 |
| `inspect --view evidence --id <one candidate>` | 30,521 | 0 | 15,653 |
| `scan --profile evidence --format summary` (motivating example) | 1,848 | 0 | 1,361 |
| `coverage --limit 20` | 5,967 | 0 | 6,271 |
| `coverage --group-by package --limit 20` | 906 | 0 | new |
| `coverage --group-by reason --limit 20` | 849 | 0 | new |
| `scan --profile evidence --format summary` (models fixture) | 1,852 | 0 | new |
| `findings --format compact --with-evidence` (models fixture) | 12,107 | 0 | new |
| `validate` | 157 | 0 | 157 |

The scan summary grew because its `coverage` object now accounts for the
recorded selection, discovery failures and declaration gaps, and states a
`complete_claim`. One full `inspect --view evidence` doubled because every
record now carries its typed subject (exact sites, scope and path) and the
local path facts are separate records. The compact shortlist with evidence
(11,752 bytes) grew by its interpretation: it now separates raw from effective
judgment counts, counts current semantic, historical, structural, undecided and
rejected records, and states each excerpt's admission and reason; it is still
well under half of one full evidence inspection. A coverage entry page shrank
because its summary is bounded: the per-package, per-reason and per-kind counts
are paged with `--group-by` instead of repeated on every page.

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

The models fixture (`testdata/acceptance/models`) adds the cases the semantic
admission decides: `first` and `second` repeat a condition over the same
Boolean parameter, and `empty_domain` repeats a condition with no variables.

| Function | Plan status | proven / refuted / unknown / missing | `predicate_equivalence` | Bytes |
| --- | --- | --- | --- | --- |
| `first` | `incomplete` | 1 / 0 / 2 / 2 | proven | 7,010 |
| `second` | `incomplete` | 1 / 0 / 2 / 2 | proven | 7,017 |
| `empty_domain` | `blocked` | 0 / 1 / 2 / 2 | refuted, with the empty valuation as its complete witness | 7,521 |

All three report `transformation_correctness: unknown`.

A sweep of all seven kinds over every candidate of the four fixtures
(`testdata/acceptance/repo`, `testdata/acceptance/boolean`,
`doc/examples/motivating`, `testdata/acceptance/models`): 50 plans (46
`incomplete`, 4 `blocked`, none `obligations_met`), 48 kind/rule pairs refused,
and no plan with a `transformation_correctness` other than `unknown` or one
that certifies a transformation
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
- Coverage breakdowns: `coverage --group-by package` and `--group-by reason`
  (`rille.coverage-groups/1`), and the compact shortlist with evidence.
- Real-CLI refusals: a declaration selector printed for `native` used with
  `--target js` (exit 2); an obligations response over its byte budget (2); a
  compact page with no fitting record (2); `--module` on `ledger query` (2);
  `ledger validate --module` with a foreign module root (4). `obligations
  --kind remove_unreachable_branch` without `--site` succeeds and reports the
  row `unknown` with `specific_site_required`.
- 0.0.4 compatibility: a dataset written by the released `ec895ad` binary
  validates (`ok: true`) and pages with this tree: `findings`, `coverage` and
the compact shortlist with evidence all read it.
- Legacy surfaces: `graph` (json and text) and `audit` for
  `semantics::changed_state` and `alpha::same_name` are byte-identical between
  the 0.0.4 binary and this tree.

## Timing

Three warm runs each, release `native` build, on this repository's own module
(1,236 selected entries); no page-cache flush was possible, so there are no cold
runs ([`71-timing.stdout`](logs/gate/71-timing.stdout)):

| Workload | Seconds (3 runs) | Stdout bytes |
| --- | --- | --- |
| `scan --module . --profile evidence --format summary` | 0.718, 0.705, 0.732 | 3,206 |
| `findings --format compact --with-evidence --limit 50` | 0.047, 0.047, 0.046 | 60,659 |
| same, `--max-output-bytes 20000` | 0.046, 0.045, 0.046 | 19,825 |
| `coverage --limit 20` | 0.046, 0.047, 0.046 | 46,456 |
| `coverage --group-by package --limit 20` | 0.046, 0.046, 0.046 | 2,099 |
| `validate` | 0.267, 0.269, 0.267 | 139 |

These are absolute times of one tree on one machine, not a comparison: no
speedup is claimed. The window-only page construction is measured by
artifact read counts in the tests, not by time.

### Opening a dataset on wasm-gc

Every dataset command reads the manifest and the metadata files once. Natively
that is cheap; through `moonrun` on wasm-gc it dominates, because
`moonbitlang/x/fs` copies a file into the program one byte per host call
([`72-dataset-open.stdout`](logs/gate/72-dataset-open.stdout)):

| Module | `manifest.json` | `entries.jsonl` | native | wasm-gc | wasm-gc `version` |
| --- | --- | --- | --- | --- | --- |
| 1,030 packages | 1.19 MB | 0.61 MB | 0.019 s | 0.55 s | 0.034 s |
| 4,120 packages | 4.79 MB | 2.44 MB | 0.071 s | 2.10 s | 0.04 s |

The cost is linear in the bytes read, so it is not quadratic in rille's
reader. Timing the reader's stages on the 1,030-package dataset attributed
about 465 ms of 500 ms to reading the two large files, and about 35 ms to
parsing, digest checks and metadata validation together. The wide-module
coverage tests therefore page with budgets that hold many entries per page,
so they open the dataset dozens of times rather than once per package.

## Sandbox policy and symlinks

The linear-memory wasm build under `moonrun --policy`, the runtime `moonx
--experimental-policy` uses, with the read-only policy of
`skill/policy.readonly.example.json` pointed at a copy of the acceptance module
([`scripts/policy.sh`](logs/gate/scripts/policy.sh)):

| Step | Exit | What happens |
| --- | --- | --- |
| `73-policy-allowed`: `graph` with the module readable | 0 | the graph; only the module's `.git` is denied, and the header says so |
| `73-policy-denied`: `graph` with another directory readable | 3 | `cannot read <root>/moon.mod (under moonrun or moonx, the policy must allow reading the module)` |
| `73-policy-scan-write-denied`: `scan --out` under the read-only policy | 3 | nothing is written; the message names the first ancestor directory it could not create, not the requested `--out` |
| `74-symlink-policy-inventory`: a package directory that links outside the module | 0 | the link is not followed: discovery reports `classify_entry_failed` for `src/linked` and the claim is `discovery_incomplete` |
| `74-symlink-policy-graph`: `graph --package linked` | 3 | the linked `moon.pkg` cannot be read |
| `74-symlink-native-graph`: the same, native, no policy | 0 | the link is followed and the outside function is drawn |

So containment of a symlink that leaves the module is the policy's: rille
itself has no canonicalize call, and without a policy it reads through the
link.

## What is not measured

- **The external agent benchmark is `NOT_RUN`**, as recorded in the
  baseline. The pinned `moonbitlang/core@889712cf` workload was `NOT_RUN` when
  this gate ran (the toolchain's bundled Core `1.0.0-rc1+3c0520448` is not
  that commit); it was run afterwards from a local checkout of the commit,
  with the result 1,320 selected, 1,234 complete, 86 failed, in
  [`logs/skill/`](logs/skill/SUMMARY) steps 110–114. The gate's own numbers
  above do not include it.
- **`moonx` on the registry package is `NOT_RUN`**: v0.0.5 is not published,
  so `moonx --experimental-policy policy.json Luna-Flow/rille/cmd/rille@0.0.5`
  has nothing to fetch. The same policy files were exercised through
  `moonrun --policy` on the local build (above).
- **Symlink containment without a policy is not provided**: natively, a
  package directory linked outside the module is read.
- **No paired benchmark and no cold-cache timing.**
- **The wasm-gc file read is not changed here**: it is in the
  `moonbitlang/x/fs` dependency, and native, the release target, is not
  affected.
