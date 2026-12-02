# Changelog

All notable changes to this repository are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## Unreleased

## 0.0.3 - 2026-12-02

### Added

- `graph::Node::is_test`, `is_exit`, `is_function` and `kind_name`: read-only
  classifiers over a node's stored kind, so a consumer that only classifies
  does not pay for the defensive copy `Node::kind` makes.
- `query::GraphIndex::local_nodes(id)`: a function's own nodes in pre-order —
  the `Function` node `id` and its subtree with every nested `Function`
  subtree (an expanded callee, recursive or not) skipped by `subtree_end`,
  never by comparing function names. Empty for an id that is not in the
  graph or is not a function node.

### Changed

- `resolve::Resolver::methods_named` looks up a per-package reverse method
  index (pre-sorted `FnKey` buckets) instead of scanning every `T::name` key
  twice per call. The output is unchanged; a four-way experiment (old scan vs
  new index, on the pre- and post-change sources) confirmed it.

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
