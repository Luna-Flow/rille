# Rille v0.0.5 (unreleased): correctness closure

> Historical record, written before the release of 0.0.5 on 2026-12-04;
> its "unreleased" wording describes the tree at that time. What was released
> is in the [changelog](../../../CHANGELOG.md).

These are the correctness defects found in review after the
[final engineering closure](final-closure-report.md). Each one was
reproduced before it was fixed, and one validation gate was run on the
result. `moon.mod` still says `0.0.4`. Nothing is merged, tagged or
published. The raw logs are in
[`evaluation/release-0.0.5/v0.0.5/logs/closure/`](../../../evaluation/release-0.0.5/v0.0.5/logs/closure/README.md).
All of them were produced at `732629e`.

Each regression below was run against the code before its fix, by
restoring the old behavior in a copy of the tree. The gate repeats each of
these restorations as an identity mutant.

| Defect | Commit |
| --- | --- |
| Item-level `#cfg` ignored by the resolver indexes | `9c63984` |
| Recursion detected by display name | `2b24871` |
| Finding sites projected from bare site ids | `42e0cf5` |
| Semantic capabilities and command contracts not checked in the documentation | `ed371a1` |
| Unknown-owner sites merged by bare site id | `1caa8d7` |
| A malformed `unresolved_occurrence` read as absent | `dcd8ca8` |
| `#cfg` ignored for record and `using` items | `48e55f8` |
| Unknown-owner sites matched loosely in evidence; repeated ids in the scan reply | `57cea2e` |
| The unresolved-occurrence relation checked only by full validation | `732629e` |

Every regression runs with `moon test --target native`; the gate runs the
whole suite on all four targets.

## Target gates in the resolver indexes (`9c63984`, `48e55f8`)

- **Old failing regression.**
  - `src/scan/target_resolution_wbtest.mbt` covers:
    - mutually exclusive callees;
    - a callee excluded on every target;
    - an excluded inherent method that must not shadow an included impl;
    - an unknown item-level gate;
    - a known item-level gate in a file of unknown condition;
    - a matrix over native, js, wasm and wasm-gc.
  - Seven of these tests fail on the old index.
  - `a record excluded for the target does not type its fields` fails on
    an index that keeps excluded records.
- **Implementation.**
  - The resolver indexes a function, record or `using` only when
    `TargetGate::holds` does not return `Some(false)` for the workspace
    target. The inventory makes the same decision.
  - A condition rille does not understand keeps the definition and marks
    it unknown, and so does an understood condition in a file whose own
    condition is not understood.
- **New passing regression.** All of the above, on all four targets.
- **Gate.** Mutants `resolver-gate-ignored` (4 failing tests) and
  `record-gate-ignored` (1) are rejected.
- **Remaining limitation.**
  - An item with several `#cfg` attributes, one of them unreadable, is
    treated as unknown even when another attribute excludes it. This is
    conservative and predates the work.

## Exact identity in recursion detection (`2b24871`)

- **Old failing regression.** In `src/walk/walk_test.mbt`, `same display
  key, different declarations: not a back edge` fails on the old stack.
- **Implementation.** The recursion stack holds `ExactDefinitionKey`s, and
  a back edge still records `BackEdge(def.key)`.
- **New passing regression.** The test above, and `direct recursion is a
  back edge at any depth`.
- **Gate.** Mutant `recursion-by-name` (2 failing tests) is rejected.
- **Remaining limitation.** None known.

## Exact sites from resolved occurrences (`42e0cf5`, `1caa8d7`, `57cea2e`)

- **Old failing regression.** In `src/scan/site_anchor_wbtest.mbt`:
  - `two expansions with equal site ids give two exact sites` fails on the
    first-owner projection.
  - `two unknown-owner expansions with equal site ids stay two sites` and
    `unknown-owner findings of two entries are not merged by site id` fail
    when unknown-owner occurrences are collapsed.
  - `the legacy scan reply lists each bare site id once` fails when the
    reply repeats ids.
  - In `src/evidence/unresolved_anchor_wbtest.mbt`, `an unknown-owner
    anchor matches only the site of its own occurrence` fails when
    evidence ignores the occurrence.
- **Implementation.**
  - **Building the sites.** A finding's sites are built from its resolved
    occurrences: one site per (site, owning declaration). An owner is
    never guessed. A site whose owner is unknown also names the
    occurrence it was observed at. Two such observations are therefore
    never one site, one finding or one candidate because their bare site
    ids are equal. The entry stays partial, and admission still refuses
    any semantic record over such a site.
  - **The dataset field.** The dataset stores that occurrence as
    `unresolved_occurrence` (entry id and node), only on sites without a
    declaration. Owned sites carry no such field, so their candidate ids
    are byte-for-byte unchanged.
  - **Readers.** Candidate ids, subject site keys, compact and group site
    counts and evidence site matching all use this exact identity, and
    `obligations --site` refuses a site text that names more than one
    site. The `rille.scan/1` reply keeps its earlier shape: each
    bare site id once.
- **New passing regression.** All of the above. The dataset tests include
  candidate identity, an unchanged legacy encoding, compact and group
  counts, and validation of the site/occurrence relation.
- **Gate.** Mutants `site-first-owner` (3), `unresolved-collapsed` (2),
  `evidence-site-unresolved-ignored` (1) and `scan-reply-repeats-sites` (1)
  are rejected.
- **Remaining limitation.**
  - An expansion whose start is shared by two declarations stays unowned.
  - A dataset built between the first exact-site work and `42e0cf5` can
    record a guessed owner. Such a dataset is refused by validation and
    by listing, not read. No release wrote one. The Core dataset written
    by the build of `2f20d94` validates and lists normally.

## One validation contract for unresolved occurrences (`dcd8ca8`, `732629e`)

- **Old failing regression.** `src/dataset/unresolved_site_wbtest.mbt`:
  - A re-sealed dataset with a malformed field passed compact findings.
  - A re-sealed dataset with an owned site that names an unresolved
    occurrence, or an unresolved site that names another occurrence, was
    refused by compact findings only for an unrelated reason.
- **Implementation.** The relation checks moved out of `validate_full` into
  one function. Full validation, compact findings, grouped findings and
  the stored candidate sites of evidence subjects all call it, so each of
  them rejects these cases:
  - a malformed field;
  - an owned site that carries an unresolved occurrence;
  - an unresolved site that names another occurrence.

  A site without the field passes, as every site before the field did.
- **New passing regression.** Every case is refused, with its own reason,
  by full validation, compact findings, grouped findings and evidence
  reading. `a historical site without the field stays readable everywhere`
  covers the compatible case.
- **Gate.**
  - Mutants `compact-skips-relation` (1) and `relation-lenient-malformed`
    (1) are rejected.
  - A first mutant, which made only the compact site key lenient,
    survived. That branch is unreachable behind the shared check, so the
    mutant changes no behavior; the
    [closure log](../../../evaluation/release-0.0.5/v0.0.5/logs/closure/README.md)
    explains it.
- **Remaining limitation.** `rille obligations` read candidate sites only
  by their text and did not itself check the relation; a dataset that broke
  the relation failed `validate`. Fixed after this report, before the
  release, in `4c7dc28`: the planner's evidence set runs the same check, and
  a regression over a candidate without typed evidence covers it.

## Executable documentation facts (`ed371a1`)

- **Old failing regression.** The register had 20 facts. It did not check:
  - the proposition catalog;
  - the semantic model version, kind and limits;
  - admission subjects and effects;
  - the dischargeable obligation rows;
  - certification claims;
  - required command arguments;
  - schema names;
  - flag bounds.
- **Implementation.**
  - Twelve new facts.
  - Where no single source constant decides a fact, the checker reads a
    contract table that a white-box test verifies against the code:
    - the proposition catalog, against the producers;
    - the admission contract, against `admit`;
    - command contracts and limits, against `parse_args`.
- **New passing regression.** 32 of 32 facts hold. 26 new mutations, in
  documentation and in code, each fail their intended fact, together with
  the 38 earlier ones.
- **Gate.** Steps `30` and `31`: 32 facts hold, 64 of 64 mutations
  killed.
- **Remaining limitation.** Invocations are recognized as text.

## Validation gate

| Check | Result |
| --- | --- |
| `moon fmt`, `moon check --target all`, `moon info` | exit 0 |
| `moon test`: native, wasm-gc, js, wasm | 510/510 on each |
| release builds, native and wasm | exit 0; SHA-256 recorded |
| validation harness | identical to the committed `measurements.json` |
| skill fixtures and verification module, four targets | 21/21 and 2/2 on each |
| seven fixture mutants (P10–P70) | all rejected (2, 1, 2, 3, 1, 1, 1 failing tests) |
| identity mutants | 13 rejected, one equivalent mutant explained |
| documentation facts and mutations | 32/32 hold; 64/64 killed |
| runner, bash 3.2.57 and zsh 5.9 | every check passes |
| dataset written by the 0.0.4 binary | validates; `findings`, `coverage` and compact evidence read it |
| legacy `graph` (json, text) and `audit` | byte-identical to 0.0.4 |
| byte budgets, refused ledger operations, policies | every status identical to the earlier final gate |
| plan sweep, all seven kinds | 50 plans, none certifies a transformation, 48 pairs refused, no violation |
| Core `889712cf` `builtin` | 1,274/1,274 complete, 0 failed, same selected declaration set and candidate ids as before these fixes |

### Core before and after

`moonbitlang/core@889712cf` (tree `7ac46564…`), package `builtin`,
target `native`. The comparison is between the build of `2f20d94` and the
build of `732629e`.

- **Unchanged:**
  - the 1,274 selected declarations, all complete;
  - the 147 candidates, with the same ids;
  - the 356 exact sites, none without an owner;
  - all 564 evidence records;
  - the 51 target-excluded declarations of `builtin`. None of them is an
    entry or an expanded callee, and the 46 entries the earlier recovery
    dropped are all still excluded.
- **Changed:**
  - 50 calls that were `ambiguous` now resolve to the one definition built
    for `native`. 36 of them expand, and 14 stop at the depth limit.
  - 4 back edges were a trait impl calling an inherent method of the same
    display name. They now expand.
  - The 475 calls only the new graphs have are inside those newly
    expanded callees: 301 depth limits, 100 extern stubs and 74 untyped
    receivers.
  - Because of those calls, 3 entries' resolution stage went from
    complete to partial.

The dataset id changes because the graphs differ.

The final engineering closure said the fixture mutants failed
"P10 1, P20 2". Its own logs, like these, show P10 2 and P20 1.

## Not run

- The full manual site build. It is NOT_RUN for the reason recorded in
  the final engineering closure. The manual's catalog check passes.
- The registry smoke test. It needs `Luna-Flow/rille@0.0.5` published.
- The external agent benchmark. It is a paid experiment and was not
  authorized.

## Open before a release

Independent review and approval. After that come the version bump, merge,
tag and publication, which are the owner's decisions.
