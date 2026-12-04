# Documentation fact audit (v0.0.5 working tree)

> Historical record, written before the release of 0.0.5 on 2026-12-04;
> its "unreleased" wording describes the tree at that time. What was released
> is in the [changelog](../../../CHANGELOG.md).

Each row below is a statement in the documentation that disagreed with the
code, the generated interfaces or the actual CLI help at revision `4dbe1ee`.
Every row was checked again at the latest HEAD, then corrected. "Before"
cites the file and line at `4dbe1ee`. "After" names the corrected text and
the commit that holds it. "Verified by" names the code that is the
authority and, where a command checks the statement, the step in
[`evaluation/release-0.0.5/v0.0.5/logs/skill/`](../../../evaluation/release-0.0.5/v0.0.5/logs/skill/SUMMARY)
that ran it. A row says "source read" when no command can check the
statement and the code was read instead.

Commits: `fff60be` (manual, API pages, README, catalogs) and `72a151c` (skill
handbook, references, fixtures, ledger session). The logs were produced at
`72a151c` on a clean tree (steps 04 and 05) with the release builds of that
revision. Production code is unchanged since `ec40db2`
(`git diff ec40db2 HEAD -- src` is empty).

## Corrections

| ID | Before (`4dbe1ee`) | After | Verified by | Result |
| --- | --- | --- | --- | --- |
| evidence-repeated-condition | `doc/manual/design/evidence.md:28-33`: `region_compatibility` is "the conditions are in the same region kind"; `same_runtime_value` is "binding + reaching definition + stability"; both it and `predicate_equivalence` are necessary | `same_region_kind` is kind equality; `region_compatibility` and `same_runtime_value` are always `unknown`; only `predicate_equivalence` is necessary; path facts are separate exact-site records (`design/evidence.md`, `fff60be`) | `src/evidence/evidence.mbt:888-889`, `1005-1050` (source read); steps 37 and 39 list the records and their `necessary` flags | confirmed, corrected |
| evidence-shape | `doc/manual/design/evidence.md:59-61`: `region_compatibility` is "the same execution-region kind"; `same_effect_categories` | `same_region_kind`, `region_compatibility` (unknown), `same_effect_kinds`, `behavior_equivalence` (unknown, necessary); `deep_nesting` and `decision_density` get no records (`fff60be`) | `src/evidence/evidence.mbt:1155-1296`, `1376-1380`; step 35 (`evidence_id_count: 0` for `deep_nesting`); step 47 (`behavior_equivalence` under `necessary_not_planned`) | confirmed, corrected |
| semantic-value-propositions | `doc/manual/design/semantic.md:43` ("Value propositions"): implied a runtime-value result | the local reaching-definition state, Bool alias admission, joins, invalidation, the 4-definition, 256-node and 12-variable bounds, global formula vs path premise; no runtime-value theorem (`fff60be`) | `src/semantic/version.mbt:13,19,23`; `src/semantic/semantic.mbt:783-788` (source read) | confirmed, corrected |
| skill-obligations-before-edit | `skill/references/workflow.md:69`: "every necessary obligation must be `proven`"; `skill/references/transformations.md:4`: "the analyzer computes the first part" | two rows can be discharged by the analyzer; the rest are resolved independently; an `incomplete` plan forbids claiming proof, not an isolated experiment (`SKILL.md` G4, `transformations.md`, `workflow.md`; `72a151c`) | `src/obligation/obligation.mbt:356`; step 52 (no plan of 11 candidates x 7 kinds certifies; none reaches `obligations_met`); step 42 (`incomplete` with `predicate_equivalence` proven) | confirmed, corrected |
| skill-analyzer-fact | `skill/references/claims.md:77`: an `analyzer_fact` "cites the machine judgment exactly" | it cites an admissible record's effective judgment; historical, rejected and undecided records only as `inconclusive` (`72a151c`) | `src/ledger/validate.mbt:276-305`; step 86 (a rejected record cited as `supports` is refused, exit 4, nothing appended) | confirmed, corrected |
| skill-triage-commands | `skill/references/triage.md`: recipe commands without `--db`/`--ledger`, rule names without the `structural/` prefix; "Three candidates refuted ... reduce the priority" | every command complete; exact rule IDs; "several candidates refuted by one mechanism" lowers priority and refutes nothing else (`72a151c`) | `src/cmd/rille/args.mbt` usage (step 01); steps 35-37 run the recipe | confirmed, corrected |
| skill-ledger-session | `skill/examples/ledger-session.md:64`: claim "the second test reads a different value of `current`", contradicted only by an assignment; `:21` 1,151 bytes; `:38` `evidence_count` 9 | regenerated on the P10 fixture: a merge claim refuted by a structured witness, the reaching-definition record cited as `inconclusive`, a refused upgrade, a finite-domain claim; sizes from this run (`72a151c`) | steps 31, 37, 81-99 | confirmed, replaced |
| skill-command-requirements | `skill/references/commands.md`: no mention that `--with-evidence` needs `--format compact`, `inventory --package` needs `--format summary`, `scan --format summary` needs `--out`; every example through `moonx ... @0.0.4` | a "Requirements the parser enforces" table with the exact messages; published 0.0.4 vs pinned build matrix; `moonrun --policy` invocation (`72a151c`) | `src/cmd/rille/args.mbt:440,503,582,592`; steps 65-68 (exit 2 with those messages); steps 19 (0.0.4 refuses compact, obligations, inventory summary) | confirmed, corrected |
| skill-policies | `skill/SKILL.md:49`: "Three policies ship" over a list of four; `skill/README.md` table of three; `skill/references/troubleshooting.md:44`: "Add the missing absolute path to the policy" | four policies in every table; `ledger validate --module` also reads the module; a denial is answered with the policy for the operation inside the authorized scope; native symlink following and the untested `moonx` path stated (`72a151c`) | `skill/policy.*.example.json`; steps 70-72 (exit 3, nothing written); step 99 (module read under its own policy) | confirmed, corrected |
| skill-transformations-regions | `skill/references/transformations.md:4` (as above) and `:76`: "`region_compatibility` (equal region kinds)" | `same_region_kind` is equal kinds, `region_compatibility` is always `unknown`; the seven-kind row table kept unchanged (`72a151c`) | `src/obligation/obligation.mbt:110-121,356`; step 52 counts every kind against every rule | confirmed, corrected |
| skill-negative-control | `skill/references/verification.md:44`: "a negative control asserts that a deliberately wrong expectation is false" | the same oracle check rejects two faulty lookups, each on a named witness; P10-P70 fixtures add faulty alternatives and mutant runs (`72a151c`) | steps 26 (2 tests pass on 4 targets); steps 100 (7 mutants, each rejected at run time) | confirmed, corrected |
| skill-negative-example-bound | `skill/references/negative-examples.md:80`: heading "`replace_all` cannot hoist the trailing bound" over a body proving the bound redundant; `:95` `LinkedHashMap::set_with_hash` | "Prove a redundant bound from the actual suffix contract", with lines 2239/2264/2289/2314; `Map::set_with_hash` at `builtin/linked_hash_map.mbt:185` (`72a151c`) | Core `889712cf` (tree `7ac46564…`) reopened from a local checkout (step 110); `skill/examples/procedures/src/p20` runs the argument on a model | confirmed, corrected |
| skill-coverage-summary | `skill/references/coverage.md:36`: "The summary shows the first 20 non-complete entries" | the scan summary lists 20 under `failures` with `failures_omitted`; the `coverage` page carries counts only; discovery failures and declaration gaps are counted apart from failed entries (`72a151c`) | `src/dataset/coverage.mbt:129,254-255`; steps 31 and 33 | confirmed, corrected |
| release-labels | `README.md`, `doc/manual/tutorial/cmd/rille.md`, `doc/manual/api/*.md`: v0.0.5 items not labeled; `doc/manual/api/reason.md:3` documents `Model::new` | published 0.0.4 and the unreleased v0.0.5 working tree are named on every page that shows both; API pages follow the generated `.mbti` (`Model::program`, `Model::synthetic`, `ModelIdentity::parse`) (`fff60be`) | `src/*/pkg.generated.mbti` (source read); step 01 (help) and step 11 (0.0.4 help); step 123 (catalogs compile: 0 errors) | confirmed, corrected |

## Statements changed after this audit's run

- `doc/release/v0.0.5/implementation-report.md` and
  `evaluation/release-0.0.5/v0.0.5/README.md` said the pinned
  `moonbitlang/core@889712cf` workload was not available offline. A local
  checkout of that commit exists on the machine that ran this audit; steps
  110-114 ran the reference workload (package `builtin`, target `native`):
  1,320 selected, 1,234 complete, 86 failed, `validate` ok. Both files now say
  so. The baseline record (`evaluation/release-0.0.5/baseline/README.md`)
  describes the baseline run and is left as it was.

## Not run

- `moonx --experimental-policy` with the v0.0.5 commands: v0.0.5 is not
  published. The same policies were exercised through `moonrun --policy` on
  the release wasm build.
- The external agent benchmark.
- The manual site build: only the catalog check (`lunadoc check --compile`)
  ran.
- The repository's four-target test matrix: no production code or test
  changed after `ec40db2`, whose gate passed it. The fixture modules ran on
  all four targets (steps 20 and 26).
