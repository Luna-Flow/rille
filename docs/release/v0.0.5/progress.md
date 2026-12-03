# Rille v0.0.5 — progress register

Stage, commit, the tests that actually ran, the exact command, its status, the
unresolved issue and the next action. A target that could not run is
`NOT_RUN`, never `PASS`. Commit SHAs are filled when the stage lands.

| Stage | Commit | Status | Evidence | Next action |
| --- | --- | --- | --- | --- |
| D0 | `49f36f0` | PASS | `zh_CN` catalog: `manual/index.md`, `tutorial/workflow.md`, `tutorial/cmd/rille.md`, `design/evidence.md` translated (117 msgstr); only `msgstr` lines changed | review the Chinese pages on the docs site |
| S0 | pending | in progress | `evaluation/release-0.0.5/baseline/` | capture the pinned-worktree measurements |
| S1 | | not started | | |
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
