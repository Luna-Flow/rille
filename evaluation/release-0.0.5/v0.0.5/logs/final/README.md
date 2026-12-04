# Final engineering gate

One run of [`scripts/final.sh`](scripts/final.sh) on commit `d585df1`
(`environment.txt`; the one dirty path was this directory, being written).
Each command keeps its `.cmd`, `.stdout`, `.stderr` and `.status`. Machine
paths are replaced by `<repo>`, `<scratch>`, `<core-checkout>`,
`<core-export>` and `<v004-checkout>` (the source checkout of the 0.0.4
release whose native build is the 0.0.4 binary).

```bash
sh evaluation/release-0.0.5/v0.0.5/logs/final/scripts/final.sh \
  <repo> <scratch> <rille-0.0.4 rille.exe> <core git checkout> <core 889712cf export>
python3 -I evaluation/release-0.0.5/v0.0.5/logs/gate/scripts/sweep.py <rille.exe> <scratch>
sh evaluation/release-0.0.5/v0.0.5/logs/gate/scripts/policy.sh <repo> <scratch>
```

| Directory | What ran | Result |
| --- | --- | --- |
| [`gate/`](gate/SUMMARY) | the earlier gate script, unchanged: `moon fmt`, `moon check --target all`, tests on native, wasm-gc, js and wasm, `moon info` and its diff, the native release build, the harness, scans, coverage, budgets, the ledger, a dataset written by the 0.0.4 binary, legacy `graph` and `audit` output against 0.0.4 | 473/473 on every target; no `.mbti` change; every status as in the earlier gate; the 0.0.4 dataset validates and queries; legacy graph and audit output byte-identical |
| [`skill/`](skill/SUMMARY) | the procedure run, unchanged: fixtures and verification module on four targets, every documented command, budgets, policy denials, a ledger session, the seven fixture mutants, Core `889712cf` `builtin`, `moon fmt`, `moon check --target all`, the manual catalog check | every status identical to the earlier run; fixtures 21/21 and verification 2/2 on each target; each mutant rejected (P10 1, P20 2, P30 2, P40 3, P50 1, P60 1, P70 1 failing tests) |
| [`steps/`](steps/SUMMARY) | the release builds of native and wasm with their SHA-256, the harness against the committed `measurements.json`, the runner test in bash and zsh, the documentation facts and their 38 mutations, four source mutants of exact declaration identity, the plan sweep, the policy and symlink checks | below |

`steps/`:

| Step | Result |
| --- | --- |
| `01`, `02` release builds | exit 0; digests in `03-release-digests.stdout` |
| `10` harness vs committed measurements | identical (empty diff) |
| `20`, `21` runner, bash 3.2.57 and zsh 5.9 | 27 of 27 checks pass in each |
| `30` documentation facts | all 20 hold |
| `31` documentation checker mutations | all 38 killed |
| `40` identity baseline (a `git archive` of the commit) | 473/473 |
| `41-identity-root-by-name`: roots drawn by display name through `draw_with` | rejected: 11 tests fail |
| `41-identity-ambiguous-exact-first`: an exact identity listed twice resolves to its first definition | rejected: 2 tests fail |
| `41-identity-owner-is-root`: every site owned by the root, not its enclosing function | rejected: 3 tests fail |
| `41-identity-target-gate-ignored`: a `#cfg`-excluded declaration kept as an entry | rejected: 1 test fails |
| `50` plan sweep, four fixtures, all seven kinds | 50 plans (46 `incomplete`, 4 `blocked`), 48 kind/rule pairs refused, no plan certifies a transformation, no violation |
| `73`, `74` policy and symlink | allowed 0; denied 3; `scan --out` under a read-only policy 3, nothing written; a symlink out of the module is not followed under the policy and is followed natively |

Core (`skill/111`–`114`): dataset `dataset-810e4427…127d`, the same id as
the recovery run in [`../core-recovery/`](../core-recovery/README.md):
1,274 selected entries, all complete, 0 failed, 147 candidates,
`complete_claim: complete_known_scope`, `validate` ok.

The full site build was not run to completion (NOT_RUN). Against this
workspace, `astro build` stops with `Invalid string length` while
serializing its content store: it takes in every sibling checkout under the
workspace root. Its manifest mode, which would restrict it to this
repository, needs the `project-sync.json` that the site's CI generates, and
no local copy exists. The manual's own check (`lunadoc check --compile`,
`skill/123`) passes, and `lunadoc update` leaves the catalogs unchanged.

[`scripts/registry-smoke.sh`](scripts/registry-smoke.sh) is the smoke test
of the published package under `moonx --experimental-policy`. It needs
`Luna-Flow/rille@0.0.5` in the registry and has not been run.
