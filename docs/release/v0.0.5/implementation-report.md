# Rille v0.0.5 — implementation report

Status at this commit: every gate of the first contract is implemented and
committed, and the evidence-guided discovery flow is validated end to end on
the checked-in workloads. Review 2 found a P0 defect in the Boolean evidence
of S6; R2-1 fixed it and withdrew the path-conditioned reading, and R2-2 to
R2-6 are not implemented yet. No release is ready: `moon.mod` still says
`0.0.4`, nothing was published, tagged or merged, and no version is bumped by
this remediation.

## Gates

| Stage | State | Evidence |
| --- | --- | --- |
| D0 Chinese docs | PASS | commit `9d8eafc` on this branch (cherry-picked from `49f36f0` on `docs/release-0.0.5-zh`): 117 `msgstr` entries in `doc/locale/zh_CN/LC_MESSAGES/manual.po` for `manual/index.md`, `tutorial/workflow.md`, `tutorial/cmd/rille.md` and `design/evidence.md`; only `msgstr` lines changed, the `.pot` and the English pages are untouched |
| S0 baseline | PASS | commit `5f4aa3a`: `evaluation/release-0.0.5/baseline/` with `run_baseline.mbtx`, `measurements.json`, `README.md`; release worktree `ec895ad`, `moon check --target all` 0, 255/255 tests on four targets, fixture and self measurements, failure modes reproduced |
| S1 compact queries | PASS | commit `5b6b623`: `scan/inventory --format summary`, `findings --format compact\|--with-evidence\|--group-by`, batch `inspect`, v2 cursors, byte budgets, injected read boundary; 283/283 tests at that commit |
| S2 ledger | PASS | commit `2be0c9c`: `src/ledger` (model, codec, replay, validate, query), `rille ledger init/annotate/claim/record/decide/query/validate`, `skill/policy.ledger.example.json`; 294/294 tests at that commit |
| S3 skill protocol | PASS | commit `9bdff7b`: SKILL.md protocol section, `references/{triage,verification,claims,transformations,coverage}.md`, `examples/ledger-session.md`, v0.0.5 command table marked unpublished |
| S4 coverage and recovery | PASS | per-entry failure trace and `--declaration-id`; `coverage` in `rille.scan-summary/1`: the fixture accounts 15 selected, 14 complete, 1 partial, `invariant_ok` true, 334/334 tests at that commit |
| S5 typed obligations | PASS | `src/obligation` with a static table per `RewriteKind`, `rille obligations`, `rille.obligations/1`; `missing` is not `unknown`, nothing certifies a transformation; 349/349 tests on four targets |
| S6 bounded Boolean | PARTIAL | local Bool alias substitution (bound 4, plus a 256-node formula budget) landed, and path facts are recorded on every condition; the path-conditioned reading of `predicate_equivalence` it introduced was a **defect** and was withdrawn by R2-1, which restored exact global equivalence under `semantic-local/3` |
| S7 integration | PASS | `evaluation/release-0.0.5/v0.0.5/` (`run_validation.mbtx`, `measurements.json`, `README.md`); fmt and `check --target all` clean, 353/353 tests on wasm-gc, native, js and wasm; version deliberately not bumped, nothing published, tagged or merged |

No gate was claimed PASS without a command that ran. `moonbitlang/core@889712cf`
and the RACB-003 runs are `NOT_RUN` for the reasons in
`evaluation/release-0.0.5/baseline/README.md`.

## What the implemented half changes

Numbers are stdout bytes on the checked-in acceptance fixture, package
`semantics`, native target, same dataset both times.

| Surface | v0.0.4 | v0.0.5 | What replaced what |
| --- | --- | --- | --- |
| scan of a written dataset | 15,908 | 1,151 (`--format summary`) | the manifest is named, not printed |
| inventory | 16,962 | 576 (`--format summary --package semantics`) | counts instead of every declaration |
| listing candidates | 2,024, no source location | 2,949 with 3 exact first sites | three 3,391-byte inspects become unnecessary |
| rule overview | none | 415 (`--group-by rule`) | one aggregation pass |
| shortlist evidence | 46,959 (3 x `inspect --view evidence`) | 10,182 (`--with-evidence`, 3 candidates) | bounded summaries with at most three exact propositions |
| several candidates | one request per id | one `rille.inspect-batch/1` envelope | planned artifacts read once each |
| investigation state | none | ledger events, replayed | restart without re-reading |

The compact page is not a smaller rendering of the same data: it is derived
from candidate identity (a numeric file/line/column order, canonical site
identity, unique packages and files), so it cannot drift from the stored
records.

## Compatibility

- `rille.analysis/2` is unchanged. Every v0.0.4 dataset stays readable; the
  baseline dataset from `evaluation/release-0.0.5/baseline` validates and
  queries with the new binary.
- `rille.findings/1`, `rille.upstream` graph/audit documents and the legacy
  `rille.scan/1` reply are unchanged and covered by tests. New surfaces are
  additive: `rille.findings/2`, `rille.finding-groups/1`,
  `rille.inspect-batch/1`, `rille.scan-summary/1`,
  `rille.inventory-summary/1`, `rille.obligations/1`, `rille.ledger-*`.
- A legacy `v1` findings cursor keeps working; a compact `v2` cursor is never
  interpreted as `v1` and vice versa.
- `skill/SKILL.md` documents the new commands as working-tree (v0.0.5)
  commands, not as published ones.

## Limitations and known gaps

- **No atomic rename is available** in the file API used here. A ledger write
  is an existence check followed by a write, under a single-writer assumption;
  a partial write is detected on replay and never repaired. The contract's
  preferred rename-based atomicity is not implementable in this environment.
- **No source text in the dataset.** Ledger location validation checks the
  file against the stored source-input manifest and always checks reversed or
  negative coordinates; line bounds are checked only when a caller supplies
  text. That limitation is documented in `ValidatorInputs`.
- **No `moon info`** in this harness; the interface baseline is the committed
  `pkg.generated.mbti` set plus the empty `git diff` after `moon check`.
- **The Boolean model is still local and finite.** Substitution and path facts
  widen what it can decide, but `value_stability` and `same_runtime_value` stay
  `unknown` where a value is assigned, loop-joined or invalidated by an unknown
  call, the domain is capped at 12 parameters, and an alias chain longer than
  four is refused. Obligations are planned but never certified, so nothing in
  this milestone makes a rewrite look safe.
- **Boolean evidence is global, and path facts are inert.** `predicate_equivalence`
  is a universal statement over the exact finite model; it is never qualified by
  a path, because the conjunction of two sites' paths can be false - which makes
  any pair vacuously equal - and a lexical alias can denote a different formula
  in each scope. `semantic-local/2` did qualify it and was wrong: that model
  version is withdrawn and its records cannot discharge a plan. The recorded path
  facts are used by no proposition yet; the separate `path_unsatisfiable`,
  `path_implies_condition` and `path_implies_negation` propositions of R2-1.4
  are not implemented.
- **A plan covers only what rille computes.** The obligation table of a rewrite
  kind lists the propositions the analyzer can state, not every property the
  rewrite depends on: ownership, evaluation order and effect propagation are
  outside it, and `skill/references/transformations.md` still applies.
- **A structural dataset answers no obligation.** It holds no evidence
  records, so `rille obligations` refuses it instead of reporting `missing`
  for every obligation.
- The ledger is single-writer by design; parallel agents need separate ledgers,
  and concurrency safety is not promised.

## Reproducing this report

```bash
moon fmt
moon check --target all
moon test --target wasm-gc   # and native, js, wasm: 353/353 each
mbtx evaluation/release-0.0.5/baseline/run_baseline.mbtx   # v0.0.4 baseline
```

The ledger session in `skill/examples/ledger-session.md` is the same one the
tests build, run against `testdata/acceptance/repo`.
