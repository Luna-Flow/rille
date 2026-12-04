# Rille v0.0.5 (unreleased) — final engineering closure

> Historical record, written before the release of 0.0.5 on 2026-12-04;
> its "unreleased" wording describes the tree at that time. What was released
> is in the [changelog](../../../CHANGELOG.md).

> Superseded for the current state by the
> [correctness closure](correctness-closure-report.md), which fixes the
> defects found in review after this report and reruns the gate. This
> report is kept as the record of its own run.

The last engineering defects found in review of the v0.0.5 branch, each
reproduced before it was fixed, then one final gate. `moon.mod` still says
`0.0.4`. Nothing is merged, tagged or published. The raw logs of the final
gate are in
[`evaluation/release-0.0.5/v0.0.5/logs/final/`](../../../evaluation/release-0.0.5/v0.0.5/logs/final/README.md).

| Gate | Status | Commit |
| --- | --- | --- |
| Exact selected declaration identity | closed | `64b4070` |
| Exact declaration ownership through findings | closed | `9934273` |
| Recovery of the previously failed Core entries | closed | `b4a3eff` |
| One executable invocation and policy per command | closed | `c76c124` |
| Closed procedure gates and recovery paths | closed | `236c803` |
| No redundant full dataset validation | closed | `8686979` |
| Executable documentation facts | closed | `d585df1` |
| Final release gate | closed, with the NOT_RUN items below | this commit |

## Exact selected declaration identity

- **Reproduced defect.** Scan drew each entry's graph by looking its display
  name up again. A name with several definitions failed as ambiguous, and a
  trait impl that shared its name with an inherent method was drawn from the
  method's body. Fixtures for each shape failed on the old code: the same name
  in two files, the same name twice in one file, an inherent method and a
  trait impl, an `extern` stub and a body, and per-target `#cfg` variants.
- **Implementation.** The resolver keeps an index keyed by exact declaration
  identity: package, file, kind, owner, name and start position. Scan draws
  roots only through `draw_exact`, with no inherent-first preference, no
  fallback and no suggestions; an absent or duplicated identity is an error.
  `draw_with` and `draw_exact` share one routine, and the check that a graph
  belongs to its declaration is kept. Item-level `#cfg` is read as a
  declaration target gate: an excluded declaration is not an entry and cannot
  be selected exactly, and an unreadable gate makes its entry partial.
- **Tests.** `src/scan/exact_root_wbtest.mbt` covers the six shapes, the
  ambiguous callee, the lack of a fallback and a duplicated identity.
  `src/dataset/graph_wbtest.mbt` was strengthened, not weakened: its fixture
  now lists one file twice.
- **Results.** 473/473 on four targets. In the final gate, two source mutants
  that restore the old behavior are rejected. Drawing roots by display name
  fails 11 tests; resolving a duplicated identity to its first definition
  fails 2.
- **Remaining limitation.** Call resolution by name is unchanged: a call to a
  name with several definitions for the target stays unresolved as
  `ambiguous`. Exact identity covers selected roots and site ownership, not
  callees.

## Exact declaration ownership through findings

- **Reproduced defect.** A finding site's owner was looked up by package, file
  and display name. Two declarations with one display name in one file left
  every site unowned, so their findings merged into one candidate whose
  evidence had no model. The semantic index could also model a declaration
  with another declaration's body.
- **Implementation.** A site is owned by the declaration of the nearest
  enclosing function expansion. The match is on that expansion's start and
  checked against its display name; anything not unique stays unowned. The
  semantic index also requires the same start position, and a start held by
  more than one function gets no model.
- **Tests.** `src/scan/ownership_wbtest.mbt` covers a method and an impl in
  one file, and a repeated expansion. `src/evidence/evidence_wbtest.mbt`
  covers per-declaration models for same-name and target-gated declarations.
- **Results.** In the final gate, owning every site by the root fails 3
  tests, and ignoring the target gate fails 1.
- **Remaining limitation.** An expansion whose start is shared by two
  declarations is left unowned rather than guessed.

## Recovery of the previously failed Core entries

- **Reproduced defect.** `moonbitlang/core@889712cf`, package `builtin`,
  target `native`: 1,320 selected entries, 86 failed. 81 failed as ambiguous,
  4 because the drawn graph belonged to another declaration, and 1 as an
  `extern` stub.
- **Implementation.** No Core-specific code. The fixes above, plus a
  `target_excluded_declaration` diagnostic, so that a declaration not built
  for the target is recorded rather than silently dropped.
- **Results.** 1,274 selected, 1,274 complete, 0 failed. 47 of the 86 now
  complete; each root matches its declaration, and each gives the same entry
  under its exact selector. The other 39, and 7 entries previously counted
  complete, are declarations whose `#cfg` excludes `native`. All 46 are
  matched to their diagnostic. Candidates 127 → 147: 126 unchanged, 1 gone
  (owned by an excluded entry), 21 new (owned by recovered entries). No
  judgment or necessity of an unchanged candidate changed. The final gate
  reproduces the same dataset id, `dataset-810e4427…127d`
  ([`core-recovery/`](../../../evaluation/release-0.0.5/v0.0.5/logs/core-recovery/README.md)).
- **Remaining limitation.** The selected total fell by 46. The diagnostic and
  `dropped-entries.json` account for every one, and none is a hidden failure.

## One executable invocation and policy per command

- **Reproduced defect.** The procedures ran rille through unquoted command
  strings (`$R`, `$AR`, `$Q`, …). A path with a space split, and nothing tied
  a command to the policy it needed. The `ledger-module` policy was missing.
- **Implementation.** `skill/scripts/rille-run.sh` defines
  `rille_run <class> <arguments>`. The class (`readonly`, `query`, `artifact`,
  `ledger`, `ledger-module`) selects the policy in wasm mode. Arguments pass
  as single words, with no `eval`, and the runner's own refusals return 125.
  Every procedure uses it.
- **Tests.** `skill/scripts/rille-run.test.sh` runs 27 checks: both modes, a
  path with spaces and non-ASCII characters, denials that write nothing, and
  a note full of shell metacharacters.
- **Results.** 27/27 in bash 3.2.57 and zsh 5.9 against both release builds.
  A word-splitting mutant and an `eval` mutant each fail 14 checks.
- **Remaining limitation.** In native mode the class is checked but no policy
  is enforced.

## Closed procedure gates and recovery paths

- **Reproduced defect.** Gates G0–G6 were a list with no transitions. P10
  removed a branch "after G3–G5" although G4 is that removal, and its ordered
  domain formula held only for pure predicates.
- **Implementation.** `skill/references/gates.md` defines a closed state
  machine: seven states, five terminal dispositions, the only allowed
  transitions, one narrowing back to G2, and the record each gate writes.
  P10 is corrected. `skill/examples/traces.md` gives a trace for every
  procedure, each with its reject or defer branch.
- **Tests.** The documentation fact `trace-transitions` checks every trace
  row against the transition table. Two mutations show it fails when a trace
  skips G5 and when the table drops a transition.
- **Remaining limitation.** The traces come from the fixture runs, not from
  an external agent session.

## No redundant full dataset validation

- **Reproduced defect.** P01 ran a full `validate` after every scan,
  including exploratory datasets the report never cites.
- **Implementation.** A fresh controlled dataset is validated once, before
  any G6 record, report or acceptance that cites it. An untrusted or resumed
  dataset is still validated at once.
- **Results.** With one dataset, nothing changes. With an exploratory
  package scan, one `validate` is removed: on Core, 0.15 s of about 2.1 s.
  The cited dataset is byte-identical in both modes. A corrupt graph that no
  query read is caught only by `validate`, so the validation before a report
  stays
  ([`validation-deferral/`](../../../evaluation/release-0.0.5/v0.0.5/logs/validation-deferral/README.md)).
- **Remaining limitation.** Timed natively only, three runs per mode.

## Executable documentation facts

- **Reproduced defect.** Documentation facts had been checked by hand, once
  ([`doc-fact-audit.md`](doc-fact-audit.md)), and had drifted. The README's
  sample producer line named `0.0.3`. The audit API page wrote `Json` for
  `@json.Json`. The skill publish job's bundle list lacked the runner, two
  policies, the gate table, the traces and every procedure file.
- **Implementation.** `scripts/doccheck/facts.json` registers 20 facts, each
  with `fact_id`, `documentation_location`, `code_authority`,
  `expected_fact` and `verification_method`.
  `moon run scripts/doccheck/check.mbtx` checks each fact against its
  authority. The authorities are the `rille help` text, `pkg.generated.mbti`,
  the kind tables and aliases in `src/obligation`, the rule ids, the runner's
  classes, the exit statuses, the gate table and `moon.mod`. One exception is
  registered (P40 names an `abstraction_design` kind only to forbid it); an
  exception that excuses nothing fails. The check runs in CI, in
  `just ready` and before the skill is published
  ([`scripts/doccheck/`](../../../scripts/doccheck/README.md)).
- **Tests.** 38 mutations, in documentation and in code. Each one must fail
  the fact it names.
- **Results.** 20/20 facts hold; 38/38 mutations killed.
- **Remaining limitation.** Invocations are recognized as text. The checker
  verifies commands, flags, values and classes, not what a command prints.
  Release reports are history, so only their links are checked.

## Final release gate

| Check | Result |
| --- | --- |
| `moon fmt`, `moon check --target all`, `moon info` | no change, exit 0, no `.mbti` change |
| `moon test`: native, wasm-gc, js, wasm | 473/473 on each |
| release builds, native and wasm | exit 0; SHA-256 recorded |
| validation harness | output identical to the committed `measurements.json` |
| skill fixtures and verification module, four targets | 21/21 and 2/2 on each |
| seven fixture mutants (P10–P70) | all rejected |
| new identity mutants (4) and documentation mutations (38) | all rejected |
| runner, bash and zsh | 27/27 each |
| dataset written by the 0.0.4 binary | validates; `findings`, `coverage` and compact evidence read it |
| legacy `graph` (json, text) and `audit` | byte-identical to 0.0.4 |
| plan sweep, all seven kinds | 50 plans, none certifies a transformation, 48 pairs refused, no violation |
| byte budgets | every over-budget page refused (exit 2); the ledger query budget refused (exit 4) |
| refused ledger operations | change no stored bytes (`ledger: the dataset bytes are unchanged by ledger writes`, `ledger: every path alias and overlap is refused before writing`, dataset digest before and after the session) |
| policies | denied reads and writes exit 3 and write nothing; a symlink out of the module is not followed under a policy |
| Core `889712cf` `builtin` | 1,274/1,274 complete, 0 failed, same dataset id as the recovery run |
| manual catalogs | `lunadoc check --compile` passes; `lunadoc update` changes nothing |

Each remaining compatibility property is held by tests that pass on all four
targets:

- `semantic-local/2` and `/3` stay readable, historical and never decisive:
  `cross-consumer: withdrawn evidence is readable, historical and never a
  current proof` and `admission: withdrawn models stay readable and are never
  decisive`.
- Proposition-specific subject admission: the two `cross-consumer` tests over
  a subject the proposition does not take.
- Empty-domain counterexamples: `witness: an empty-domain refutation blocks
  the plan`.
- Compact, ledger and obligation admission agree: the `cross-consumer` tests.
- All seven obligation tables are complete: `the table enumerates seven
  kinds with their exact ordered rows`.
- No transformation is certified: `a plan never certifies a rewrite`.
- Coverage selection accounting: `coverage bound: aggregates page every group
  once and sum to the accounting`.
- Exact-root recovery does not make ambiguous callees look resolved:
  `ambiguous callees stay unresolved and explicit name lookup stays an error`.

Not run:

- **The full manual site build.** Against this workspace, `astro build` stops
  with `Invalid string length` while serializing its content store, because
  it takes in every sibling checkout under the workspace root. Its manifest
  mode needs the CI-generated `project-sync.json`, which does not exist
  locally. The manual's own catalog check passes.
- **The registry smoke test.**
  [`registry-smoke.sh`](../../../evaluation/release-0.0.5/v0.0.5/logs/final/scripts/registry-smoke.sh)
  is prepared. It needs `Luna-Flow/rille@0.0.5` published.
- **The external agent benchmark**, which is a paid experiment and was not
  authorized.

## Unresolved limitations

- Callees are still resolved by name; ambiguous ones stay unresolved.
- The manual catalogs carry translation debt from before this work:
  - zh_CN: 2 fuzzy and 232 untranslated messages of 987;
  - ja_JP: 2 fuzzy and 339 untranslated.
- A missing `manifest.json` is reported as invalid JSON ("Unexpected end of
  file") rather than as a missing file. The exit status (4) is right; the
  message is not.
- The limitations listed in the
  [implementation report](implementation-report.md#limitations) stand.
- Bumping the version, merging, tagging and publishing wait for independent
  review.
