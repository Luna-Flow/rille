# Correctness closure gate

One run of [`scripts/closure.sh`](scripts/closure.sh) on commit `732629e`
(`environment.txt`; the one dirty path was this directory, being written),
from 00:20 to 00:31 UTC. It is the earlier final gate
([`../final/`](../final/README.md)) with its output here, more identity
mutants, the plan sweep and policy checks, and Core scanned by the build of
`2f20d94` (before these fixes) and by this build. Each command keeps its
`.cmd`, `.stdout`, `.stderr` and `.status`. Machine paths are replaced by
`<repo>`, `<scratch>`, `<core-checkout>` and `<core-export>`.

```bash
sh evaluation/release-0.0.5/v0.0.5/logs/closure/scripts/closure.sh \
  <repo> <scratch> <rille-0.0.4 rille.exe> <core git checkout> <core 889712cf export> 2f20d94
```

| Directory | What ran | Result |
| --- | --- | --- |
| [`gate/`](gate/SUMMARY) | the earlier gate script, unchanged: format, type check, tests on four targets, interfaces, release build, harness, scans, coverage, budgets, the ledger, a dataset written by the 0.0.4 binary, legacy `graph` and `audit` output against 0.0.4 | 510/510 on every target; every status identical to the earlier final gate |
| [`skill/`](skill/SUMMARY) | the procedure run, unchanged: fixtures and verification module on four targets, every documented command, budgets, policy denials, a ledger session, the seven fixture mutants, Core `889712cf` `builtin`, the manual catalog check | every status identical to the earlier final gate; fixtures 21/21 and verification 2/2 on each target; each mutant rejected (P10 2, P20 1, P30 2, P40 3, P50 1, P60 1, P70 1 failing tests) |
| [`steps/`](steps/SUMMARY) | release builds, harness, runner in two shells, documentation facts and mutations, plan sweep, policy and symlink, identity mutants | below |
| [`core/`](core/) | Core before and after | below |

`steps/`:

| Step | Result |
| --- | --- |
| `01`, `02` release builds | exit 0; digests in `03-release-digests.stdout` |
| `10` harness vs committed `measurements.json` | identical (empty diff) |
| `20`, `21` runner, bash 3.2.57 and zsh 5.9 | every check passes in each |
| `30` documentation facts | all 32 hold |
| `31` documentation checker mutations | all 64 killed |
| `50` plan sweep, four fixtures, all seven kinds | 50 plans (46 `incomplete`, 4 `blocked`), 48 kind/rule pairs refused, no violation |
| `73`, `74` policy and symlink | allowed 0; denied 3; `scan --out` under a read-only policy 3; a symlink out of the module is not followed under the policy and is followed natively |
| `40` identity baseline (a `git archive` of the commit) | 510/510 |
| `41` identity mutants | 12 of 13 rejected; one equivalent mutant, below |
| `42-relation-lenient-malformed` | rejected: 1 test fails |

Each `41` mutant restores one earlier behavior; the native suite must fail.
Failing tests of 510, from each `41-*.stdout`:

| Mutant | Restores | Failing |
| --- | --- | --- |
| `root-by-name` | roots drawn by display name | 10 |
| `ambiguous-exact-first` | a duplicated exact identity resolved to its first definition | 2 |
| `owner-is-root` | every site owned by the root | 10 |
| `target-gate-ignored` | a `#cfg`-excluded declaration kept as an entry | 3 |
| `resolver-gate-ignored` | a `#cfg`-excluded definition kept in the resolver index | 4 |
| `recursion-by-name` | recursion detected by display name | 2 |
| `site-first-owner` | sites keyed by bare site id, first owner wins | 3 |
| `unresolved-collapsed` | unknown-owner occurrences of one site id collapsed | 2 |
| `record-gate-ignored` | a `#cfg`-excluded record kept in the field index | 1 |
| `evidence-site-unresolved-ignored` | evidence matching without the unresolved occurrence | 1 |
| `compact-skips-relation` | compact reading without the shared relation check | 1 |
| `scan-reply-repeats-sites` | the scan reply repeating a bare site id | 1 |
| `compact-lenient-unresolved` | a malformed field read as absent by the compact site key | 0: equivalent, below |
| `42-relation-lenient-malformed` | a malformed field passed by the shared relation check | 1 |

`41-identity-compact-lenient-unresolved` survived (510/510). It made the
compact site key read a malformed `unresolved_occurrence` as absent. Since
`732629e` every reader runs the shared relation check first, which rejects a
malformed field, so that branch is never reached: the mutant changes no
behavior. The script now carries the mutant that makes the shared check
lenient instead; it was run once after the gate, the same way, as step
`42-relation-lenient-malformed`, and is rejected.

`core/`: `moonbitlang/core@889712cf`, package `builtin`, target `native`.

| Measure | before (`2f20d94`) | after (`732629e`) |
| --- | --- | --- |
| selected entries, complete, failed | 1,274, 1,274, 0 | 1,274, 1,274, 0 |
| selected declaration set (`67`) | — | identical, 1,274 |
| resolution stage complete / partial | 257 / 1,017 | 254 / 1,020 |
| calls expanded | 1,589 | 1,629 |
| back edges | 14 | 10 |
| depth limits | 1,856 | 2,171 |
| unresolved: ambiguous | 58 | 8 |
| unresolved: extern stub / untyped receiver | 3,158 / 2,310 | 3,258 / 2,384 |
| unresolved: missing method / expression callee | 68 / 13 | 68 / 13 |
| expanded distinct declarations | 338 | 366 |
| candidates (ids) | 147 | 147, the same ids |
| candidates by rule | 71, 13, 8, 26, 29 | unchanged |
| distinct exact sites, sites without owner | 356, 0 | 356, 0 |
| evidence records (by proposition and judgment) | 564 | unchanged |
| target-excluded `builtin` declarations | 51 | 51, none an entry, none expanded |

Every difference is a call transition (`65`): 36 ambiguous calls now expand
and 14 reach the depth limit, because a definition excluded for `native` is
no longer an alternative; 4 back edges were a trait impl calling an inherent
method of the same display name (`Byte::to_string`, `Double::to_string`,
`StringBuilder::to_string`, `UInt16::to_string`) and now expand. The 475
calls only the new graphs have (301 depth limits, 100 extern stubs, 74
untyped receivers) are inside the newly expanded callees, and 3 entries'
resolution became partial for them. The 46 entries the earlier recovery
dropped are all still excluded and no entry (`66`). The dataset id changes
(`dataset-810e4427…127d` → `dataset-5610a220…b44f`) because the graphs
differ; `validate` is ok (`63`).

Not run: the full manual site build (NOT_RUN, as in
[`../final/`](../final/README.md)); the registry smoke test, which needs
`Luna-Flow/rille@0.0.5` published; the external agent benchmark, which is
a paid experiment and was not authorized.
