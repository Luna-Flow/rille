# Rille v0.0.5 — progress register

Stage, commit, the tests that actually ran, the exact command, its status, the
unresolved issue and the next action. A target that could not run is
`NOT_RUN`, never `PASS`. Commit SHAs are filled when the stage lands.

| Stage | Commit | Status | Evidence | Next action |
| --- | --- | --- | --- | --- |
| D0 | `49f36f0` | PASS | `zh_CN` catalog: `manual/index.md`, `tutorial/workflow.md`, `tutorial/cmd/rille.md`, `design/evidence.md` translated (117 msgstr); only `msgstr` lines changed | review the Chinese pages on the docs site |
| S0 | `5f4aa3a` | PASS | `evaluation/release-0.0.5/baseline/`: release worktree `ec895ad`, `moon check --target all` exit 0, 255/255 tests on native, wasm-gc, js and wasm; scan 16,321 B, findings 2,024 B with 2 repeated package and 2 repeated file strings, 3/3 findings without a span, inspect evidence 15,653 B; `moonbitlang/core` workload NOT_RUN | S1 |
| S1 | `5b6b623` | PASS | `scan --format summary` 1,151 B (was 15,908 B), `inventory --format summary` 576 B (was 16,962 B), `findings --format compact` 2,949 B with 3 exact first sites instead of 3 x 3,391 B inspects, `--group-by rule` 415 B, `--with-evidence` 10,182 B for 3 candidates instead of 46,959 B of inspects; 283/283 tests on wasm-gc, native, js, wasm | S2 |
| S2 | `2be0c9c` | PASS | `src/ledger` (model, codec, replay, validate, query) and `rille ledger init/annotate/claim/record/decide/query/validate`; tests cover init refusals, tampering, a missing sequence, an interrupted write, unknown references, duplicate claim ids, a copied ledger, redecision history, stale cursors, path escape, source-only claims, byte budgets and an unchanged dataset; 294/294 tests | S3 |
| S3 | `9bdff7b` | PASS | SKILL.md protocol section, `references/{triage,verification,claims,transformations,coverage}.md`, `examples/ledger-session.md`, v0.0.5 command table marked unpublished | S4 |
| S4 | — | NOT_STARTED | no per-entry failure trace, no `--declaration-id` fallback, no before/after failed count; `scan --format summary` reports the existing diagnostic counts only | S4 |
| S5 | — | NOT_STARTED | no `src/obligation`, no `rille obligations`; `transformation_correctness` stays `unknown` | S5 |
| S6 | — | NOT_STARTED | `src/semantic` and `src/evidence` unchanged: no Bool substitution, no path facts | S6 |
| S7 | this commit | PARTIAL | `moon fmt` 0, `moon check --target all` 0, 297/297 tests on wasm-gc, native, js and wasm; `docs/release/v0.0.5/implementation-report.md`; no version bump, no release notes claim, no publishing | S4-S6 before any release |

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
