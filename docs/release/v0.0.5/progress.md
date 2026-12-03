# Rille v0.0.5 — progress register

Stage, commit, the tests that actually ran, the exact command, its status, the
unresolved issue and the next action. A target that could not run is
`NOT_RUN`, never `PASS`. Commit SHAs are filled when the stage lands.

| Stage | Commit | Status | Evidence | Next action |
| --- | --- | --- | --- | --- |
| D0 | `49f36f0` | PASS | `zh_CN` catalog: `manual/index.md`, `tutorial/workflow.md`, `tutorial/cmd/rille.md`, `design/evidence.md` translated (117 msgstr); only `msgstr` lines changed | review the Chinese pages on the docs site |
| S0 | `5f4aa3a` | PASS | `evaluation/release-0.0.5/baseline/`: release worktree `ec895ad`, `moon check --target all` exit 0, 255/255 tests on native, wasm-gc, js and wasm; scan 16,321 B, findings 2,024 B with 2 repeated package and 2 repeated file strings, 3/3 findings without a span, inspect evidence 15,653 B; `moonbitlang/core` workload NOT_RUN | S1 |
| S1 | `5b6b623` | PASS | `scan --format summary` 1,151 B (was 15,908 B), `inventory --format summary` 576 B (was 16,962 B), `findings --format compact` 2,949 B with 3 exact first sites instead of 3 x 3,391 B inspects, `--group-by rule` 415 B, `--with-evidence` 10,182 B for 3 candidates instead of 46,959 B of inspects; 283/283 tests on wasm-gc, native, js, wasm | S2 |
| S2 | this commit | PASS | `src/ledger` (model, codec, replay, validate, query) and `rille ledger init/annotate/claim/record/decide/query/validate`; tests cover init refusals, tampering, a missing sequence, an interrupted write, unknown references, duplicate claim ids, a copied ledger, redecision history, stale cursors, path escape, source-only claims, byte budgets and an unchanged dataset; 294/294 tests | S3 |
| S2 | | not started | | |
| S3 | | not started | | |
| S4 | | not started | | |
| S5 | | not started | | |
| S6 | | not started | | |
| S7 | | not started | | |

## Environment

- Worktree: this checkout, branch `milestone/v0.0.5`.
- Released baseline: `v0.0.4`, commit `ec895ad6bb55c3d5c84123c029438fcb691907b6`,
  in the pinned worktree `scratch/baseline-worktree`.
- Toolchain: recorded in `evaluation/release-0.0.5/baseline/measurements.json`
  (`moon_version_all`).
- The reference workload `moonbitlang/core@889712cf` is not available offline,
  so it is `NOT_RUN`; the checked-in acceptance fixtures and this repository are
  the measured workloads.

## Gates

- Each stage runs `moon check --target all` and `moon test` for the supported
  targets before its commit. `moon info` is not a command this harness may
  start; `moon check` refreshes `pkg.generated.mbti` and `git diff` is the
  interface evidence.
- No stage merges, tags or publishes anything.
