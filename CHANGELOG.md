# Changelog

All notable changes to this repository are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## Unreleased

## 0.0.5 - 2026-12-04

No command certifies that a transformation is correct. A structural candidate
is a hypothesis; `obligations` lists what a rewrite would have to prove, and
the investigator decides.

### Added

- Bounded summaries: `inventory --format summary [--package P]` prints
  `rille.inventory-summary/1`, and `scan --out <dir> --format summary` prints
  `rille.scan-summary/1` with coverage accounting instead of the manifest.
- Compact candidate queries: `findings --format compact` (`rille.findings/2`)
  pages candidates with their first exact sites, and `--with-evidence` adds
  bounded evidence summaries that separate raw from effective judgments and
  state each excerpt's admission.
- Grouped findings: `findings --group-by rule` (`rille.finding-groups/1`).
- Batch inspection: a repeated `inspect --id` prints one
  `rille.inspect-batch/1` envelope and reads each planned artifact once.
- Exact output byte budgets: compact pages, groups, batches, coverage pages and
  obligation plans fit `--max-output-bytes` exactly, all or nothing.
- Explicit coverage accounting: discovery failures are recorded and bound into
  the snapshot identity, every entry stores its stage statuses, the summary
  states a `complete_claim`, and `rille coverage` pages entry traces
  (`rille.coverage/1`) or per-group counts (`rille.coverage-groups/1`).
- Exact declaration selectors: `inventory` and `coverage` print a framed
  `rille.declaration/1:` selector, bound to its snapshot and target, that
  `scan --declaration-id` accepts exactly.
- Separate site-scoped path evidence: `path_unsatisfiable`,
  `path_implies_condition` and `path_implies_negation` are local records per
  exact site, apart from the global `predicate_equivalence`. An unreachable
  path makes an implication `unknown`, never vacuously `proven`.
- Seven rewrite obligation kinds: `rille obligations --kind <kind>` lists the
  fixed obligation table of `remove_repeated_condition`, `hoist_condition`,
  `merge_branches`, `extract_function`, `fuse_loops`, `cache_value` and
  `remove_unreachable_branch` for one candidate (`rille.obligations/1`). Only
  two rows can be discharged by the analyzer.
- Append-only investigation ledger: `rille ledger
  init|annotate|claim|record|decide|query|validate`, a hash-chained event log
  next to a dataset that never writes the dataset. `ledger validate --module`
  checks cited source locations against the module read-only.
- Operational Skill procedures P00–P70: a pre-flight, gates G0–G6 as a closed
  state machine, one procedure per task (P10 branch elimination to P70
  regression), the `rille_run` wrapper with one policy per authority class,
  runnable probe fixtures and worked traces.
- Minimal distinguishing probes: P02 designs the smallest experiment that
  separates the behaviors a claim distinguishes, strongest counterexample
  first.
- Documentation fact checks: `scripts/doccheck` checks 32 documentation facts
  against code, help output and workflow files, and a mutation set of 64
  faults shows each check fails when its fact is broken.

### Changed

- `rille version` and every producer now report `0.0.5`.
- Exact declaration root resolution: `scan --entry` and the roots of a scan
  resolve to exact declarations; a duplicated identity is ambiguous, never its
  first definition.
- Target-aware resolver indexes: a function, record or `using` excluded by an
  item-level `#cfg` for the workspace target is not indexed; an unknown
  condition keeps the definition and marks it unknown.
- Exact recursion identities: back edges compare exact definition keys, not
  display names.
- Exact site and occurrence identities: a finding's sites are built from its
  resolved occurrences, one per site and owning declaration; an owner is never
  guessed.
- Occurrence-scoped unknown ownership: a site whose owner is unknown also names
  the occurrence it was observed at (`unresolved_occurrence`, only on such
  sites), so two such observations are never merged by site id. Owned
  candidate ids are unchanged.
- Corrected `semantic-local/4` Boolean evidence: `predicate_equivalence` is a
  universal statement over the exact finite model and exactly the candidate's
  sites, never qualified by a path; an immutable Bool alias is substituted per
  scope. Records of `semantic-local/2` and `semantic-local/3` datasets stay
  readable as historical observations and establish nothing current.
- Canonical model identity decoding: a `model-identity/v1` is decoded
  completely and must re-encode to exactly the stored text.
- Centralized evidence admission: one function, `interpret_evidence`, decides
  what a validated record may be taken to say, for the obligation planner, the
  ledger and the compact summary alike.
- `validate` runs the validated evidence reader on every evidence artifact.

### Fixed

- Item-level `#cfg` was ignored by the resolver indexes, including for records
  and `using` items.
- Recursion was detected by display name.
- Finding sites were projected from bare site ids, with the first owner
  winning; unknown-owner sites of one site id were merged.
- Evidence matched unknown-owner sites loosely, and the `rille.scan/1` reply
  could repeat a bare site id.
- A malformed `unresolved_occurrence` was read as absent, and the
  site/occurrence relation was checked only by full validation; compact
  findings, grouped findings, evidence subjects and the obligation planner now
  refuse a candidate that breaks it.
- A findings cursor no longer wraps an oversized offset to a valid position.

### Deprecated

- The rewrite kinds `merge_repeated_condition`, `merge_similar_branches` and
  `merge_similar_loops` are deprecated aliases; a plan reports the canonical
  kind.
- Reading the 0.0.4 data format: 0.0.5 still reads datasets written by 0.0.4,
  and 0.0.6 will drop that compatibility (see the
  [release lifecycle](doc/manual/release-lifecycle.md)).

### Compatibility

- `rille.analysis/2` datasets written by 0.0.4 validate and query.
  `rille.findings/1`, the graph and audit documents and the `rille.scan/1`
  reply keep their shape; apart from the producer version, the graph and
  audit output of the 0.0.4 binary and of this release are byte-identical.
- A legacy `v1` findings cursor keeps working; a compact `v2` cursor is never
  read as `v1`.

### Validation

- `moon test`: 511/511 on native, wasm-gc, js and wasm.
- Skill procedure fixtures 21/21 and the verification module 2/2 on each
  target; 32/32 documentation facts.
- Details and logs: [`doc/release/v0.0.5/`](doc/release/v0.0.5/correctness-closure-report.md).

## 0.0.4 - 2026-12-03

### Added

- `inventory`: a target-aware, pure repository inventory. It uses the
  module's declared source directory, each package's `moon.pkg`, and the
  target-specific file selection; test files and target-excluded files keep
  typed exclusion records. Parser reports, unreadable files, missing
  packages and unknown target conditions are retained. Counters are derived
  from typed records, and `discovered = selected + excluded` and
  `requested = complete + partial + failed + not_run` are checked.
- `scan`: repository, package, file and function scans over one inventory and
  one resolver. `--package` and `--file` contribute scopes by union;
  `--entry` refines them. Ambiguous selectors raise with their candidates.
  `--findings selected|reachable` separates reporting from resolution.
  `--profile structural|evidence` separates the v0.0.3 rules from local
  semantic evidence.
- `rille.analysis/2`: a persistent dataset (`manifest.json`,
  `inventory.jsonl`, `entries.jsonl`, `candidates.jsonl`,
  `diagnostics.jsonl`, `statistics.json`, `evidence/`, `graphs/`) with
  structured snapshot, declaration, site, occurrence, candidate, rule and
  evidence identities. Candidate ids are deterministic within a snapshot.
  Cross-entry structural deduplication keeps every occurrence. Statistics
  are derived, never hand-counted.
- `findings` and `inspect`: bounded, deterministic queries over a stored
  dataset. `--limit`, `--cursor`, `--max-nodes` and `--max-output-bytes`
  bound responses; truncation is explicit; cursors are bound to the dataset
  snapshot and filters.
- Parser-free semantic projection in `syntax` and local analysis in
  `semantic`: lexical `BindingId`, immutable and mutable bindings, assignment
  and its left-hand side, sequential composition, if/else and guards,
  returns, short-circuit `&&`/`||`/`!`, explicit unsupported constructs with
  spans, execution regions, and conservative effects. Reaching definitions
  are unioned at branch joins; loops are analyzed once and marked
  conservative.
- `reason`: finite Boolean reasoning by exhaustive enumeration over a
  validated immutable-Bool-parameter domain (default maximum 12), with
  `true`, `false`, `atom`, `not`, `and`, `or`, SAT, implication, equivalence,
  contradiction and tautology. Decisions are `Proven(evidence)`,
  `Refuted(counterexample)` or `Unknown(reason)`; budgets are explicit; an
  independent reference evaluator is tested against the decision evaluator.
- Evidence for the existing five rules, with priority on
  `repeated_condition_text`: text equality, lexical binding correspondence,
  reaching-definition correspondence, value stability, region compatibility
  and predicate equivalence, plus necessary rewrite obligations. Shape rules
  get conservative region and effect-category evidence and never claim
  behavioral equivalence.
- Acceptance fixtures for duplicate names, cross-file and cross-package
  calls, target-specific files, missing packages, parser failures, shadowing,
  mutable reassignment, branch joins, unknown calls, loops, Boolean
  implication/equivalence, unsupported syntax and a changed-state
  anti-rewrite case.
- `skill/SKILL.md` documents the inventory -> scoped scan -> bounded query ->
  inspect evidence -> validate -> rewrite -> rescan workflow, with read-only
  and artifact-writing WASM policy examples.

### Changed

- `rille version` and every producer now report `0.0.4`.
- The five structural rules are unchanged; their findings remain immutable
  observations. Evidence and rewrite obligations are attached separately.
- `rille.analysis/2` replaces the draft `rille.analysis/1`. The manifest and
  every record carry exact identity; `rille validate --db DIR` runs full
  reference validation (entries, graphs, occurrence nodes, spans and sites)
  and exits nonzero on any inconsistency.
- `scan` reports structural, resolution and semantic coverage separately; a
  structural-only profile never claims semantic completeness.
- `inspect` resolves graphs by exact entry identity and enforces its byte
  budget by raising instead of silently truncating.

## 0.0.3 - 2026-12-02

### Added

- Structural analysis: `rille audit` runs a composable `RuleSet` of five
  structural rules over a batch of entries and prints one `rille.audit/1`
  document. The rules are `structural/repeated_condition_text`,
  `structural/deep_nesting`, `structural/decision_density`,
  `structural/similar_branch_shape` and `structural/similar_loop_shape`. A
  finding is a structural hypothesis — its anchors, sites, summary and
  evidence — never a proof of a bug, a semantic equivalence or a safe
  rewrite.
- `audit::Subject`, `Rule`, `RuleSet`, `RuleReport`, `RunReport`, `Finding`,
  `RuleExecution`, `BatchEntry`, `EntryAudit` and `AuditBatch`: rules are an
  ordered monoid (`empty` and `combine`), a report is complete, partial or
  skipped, and a batch reuses one resolver so each package is read once while
  a failed entry never aborts the rest.
- Typed snapshot identity: a finding remembers the exact structural snapshot
  (`SnapshotKey`) it was made from; `RuleSet::run` validates every report and
  drops and diagnoses a finding that belongs to a different snapshot. A bare
  `NodeId` or the lossy `rille.graph/1` serialization is never used for
  finding ownership.
- `query::GraphIndex`: read-only derived views — occurrences by site,
  parents, subtrees, `local_nodes` (a function's own nodes with every nested
  `Function` subtree skipped by `subtree_end`), and exact same-expansion
  grouping (a cheap structural hash chooses the bucket; structural ADT
  equality decides, so a hash collision never joins two different subtrees).
- `--fold` and `--hide` on `rille graph --format tests`: `--fold` collapses a
  repeated expansion (a call whose callee subtree has the same sites and
  resolutions as an earlier one) to one "same as" line; `--hide NAMES` hides
  the listed function names and ends with a `hidden:` summary, keeping the
  full graph's numbers.
- `graph::Node::is_test`, `is_exit`, `is_function` and `kind_name`: read-only
  classifiers over a node's stored kind, so a consumer that only classifies
  does not pay for the defensive copy `Node::kind` makes.
- `flow`: a possible-effects summary algebra (provisional) — a bitset over
  eight `EffectKind`s with `join` as set union, `empty` as its unit and
  `unknown` as its absorbing element.

### Changed

- `resolve::Resolver` is reusable: `walk::draw_with` draws several entries of
  one workspace through one resolver, so each package is read and indexed
  once; a package that cannot be read is cached as absent.
- `graph` nodes are immutable snapshots: `GraphBuilder::finish` copies every
  node's kind and edges, and `Node::kind` returns a defensive copy, so a
  caller cannot mutate a stored graph's resolution payloads.
- `resolve::Resolver::methods_named` looks up a per-package reverse method
  index (pre-sorted `FnKey` buckets) instead of scanning every `T::name` key
  twice per call; the output is unchanged. A four-way experiment (old scan vs
  new index, on the pre- and post-change sources) found equal normalized
  finding multisets; a synthetic method-lookup benchmark (not a whole-analyzer
  speedup) recorded warm-query and incremental-build costs in
  `scripts/self-analysis/performance-manifest.json`.
- Self-analysis iteration 001: a skipped driver
  (`src/cmd/rille/self_analysis_wbtest.mbt`) enumerates every entry of every
  package and writes the whole-repo audit, and `scripts/self-analysis/` holds
  the classify/diff tools, the reviewed evidence ledger, and the compact
  experiment and performance manifests. The raw research output is generated
  under `research/` and is not committed.

## 0.0.2 - 2026-12-02

### Changed

- The guard of an arm (`p if g => b`, in a `match` or a `catch`) is a test:
  `graph::NodeKind::ArmGuard(cond~)`, kind `arm_guard`, the child of its
  `Arm` under the `guard` edge, with the steps of the guard under its `cond`
  edge. It is numbered and listed by every renderer, `--format tests`
  included. `NodeKind::Arm` keeps only its `pattern`, and
  `syntax::Guarded` has a `span`. The JSON schema is `rille.graph/1`: an
  `arm` node has no `guard` field any more, and a guard's steps move from
  `<arm>/guard<k>` to `<arm>/guard0/cond<k>`.
- Every output names its producer. `rille version` and `rille --version`
  print the version and the commit rille was built from. The JSON document
  (`graph::Graph::document`) has a `producer` object after `schema` (name,
  version, commit, module, module commit; an unknown commit is `null` with
  a `*_unknown` reason), and `text`, `tests`, `mermaid` and `dot` start
  with a comment line (`render` functions take an optional `producer`). The
  commit is written into `src/cmd/rille/build_commit.mbt` by
  `scripts/stamp-build-commit.sh` in the publish workflow; a build from a
  checkout says it has none. The module's commit is the `HEAD` of its git
  checkout, read from git's files.
- `rille graph --width N` and `--no-truncate`: the human formats cut texts
  at 80 characters by default (unchanged), at N, or not at all; JSON is
  never cut. The `render` functions take `cut~ : render::Cut` (`Width(n)`
  or `Full`, default `Width(render::default_width)`). `rille help`
  describes each format.
- An entry given as a bare name that no function has names the package's
  methods of that name in the error (`did you mean `Binary::add_ctx`?`);
  the exit status stays 5. `walk::DrawError::Entry` carries `candidates`.
- README, skill and manual describe v0.2: how to read and cite the
  producer of a graph, what a consuming round measures, the roadmap after
  discussion 14, and the re-run of the verification; catalogs zh_CN and
  ja_JP complete.
- `graph::Graph` records its `target` (JSON `target` after `depth`);
  `GraphBuilder::new` takes `target~`, `resolve::Workspace` has a `target`,
  and `config::ModuleInfo` reads `version`.

- The publish workflow calls the shared `moon-publish.yml` of `Luna-Flow/.github`
  at `@v1`, with a `dry_run` input. The issue templates are removed; the
  organisation default applies.

## 0.0.1 - 2026-12-01

### Added

- Module `Luna-Flow/rille`, created from `Luna-Flow/template`, in layers:
  `source` (`SourceFile`, `Span`), `graph` (the decision graph model: kinds
  with their texts, `FnKey`, `SiteId`, `NodeId`, `Graph` built only through
  `GraphBuilder`, the JSON form of schema `rille.graph/0`), and the
  executable `cmd/rille` with its private argument parser.
- `syntax`: the only package that imports `moonbitlang/parser` (0.4.9);
  `diagnostics` gives the parser's reports as `Diagnostic` values with
  spans. `rille parse <dir>...` reports the files that do not parse and the
  parse rate.
- `syntax::parse`: rille's view of a file (functions, record types,
  `using` items; bodies reduced to tests, exits, calls and bindings with
  their texts and spans).
- `config`: `moon.mod` and `moon.pkg` through `moonbitlang/moon_config`
  (module name, imports, target conditions as `TargetCondition`).
- `resolve`: names to definitions by what the source writes (package
  functions, `@pkg.f`, `Type::method`, methods on values whose type is
  written, `using`); everything else an `Unresolved` reason.
- `walk::draw`: the decision graph of a function, following resolved calls
  to a depth limit with back edges; `rille graph` prints it as JSON.
- `config::PackageConfig::unknown_targets`, `resolve::PackageSource::unknown_target_files`,
  `resolve::Definition::target`, `resolve::Resolver::file_target` and
  `graph::TargetChoice`: a file whose target condition rille does not
  understand is read for every target and every call resolved through it is
  marked (`target_unknown` in the JSON).
- Labelled arguments for the string parameters of `walk::draw` and of the
  `resolve::Resolver` methods.
- `render`: `text_tree`, `test_list`, `mermaid` and `dot`;
  `rille graph --format text|tests|mermaid|dot`.
- `walk` and `resolve` make each decision once per path (found by drawing
  rille's own graphs); `resolve::Resolver::defines` is removed, the walk
  decides an exit only for a name with no definition.
- Manual: the verification of v0 against the hand-drawn decision graphs of
  floating's interval product and binary power (every difference
  classified); README: what v0 does and does not do, the calls that stay
  unresolved, the JSON schema, and rille's graph of its own `Walker::call`.
- `cmd/rille` builds and runs on every target (native, wasm, wasm-gc, js),
  so its tests run in CI's default target; on wasm it runs sandboxed under
  `moonrun --policy` (and `moonx --experimental-policy` once published)
  with read access to the module only. An unreadable `moon.mod` is now
  reported as such.
- `rille` exits non-zero on every failure, with one status per kind:
  2 usage, 3 unreadable input (missing or denied by a policy), 4 broken
  `moon.mod`/`moon.pkg` or sources with parser reports, 5 an entry that
  cannot be drawn, 1 a defect. `rille parse` now reports an unreadable
  directory instead of skipping it.
- `skill/`: an agent skill in the `moonbit-community/meta-skill` form
  (`SKILL.md`, a sample sandbox policy) that runs the wasm executable under
  `moonx --experimental-policy` or `moonrun --policy`; the README says which
  `meta-skill check` items are not met and why (`miniio` 0.2.1 does not
  build with `moonc` 1.0.0-rc1).
