# Review Round 1 — response

Every item from Review Round 1, what changed, the regression that pins it and
the validation that observed it. Branch `release/v0.0.4`, baseline
`a8d0b0f71c9e38b2ab4b1f99cfdf0540d1f8c6f8`. Nothing is pushed, merged or
published.

Legend for the validation column: **T** = `moon test --deny-warn` (161 tests),
**C** = `moon check --target all --deny-warn`, **E** = `moonx run
evaluation/validate.mbtx` (checked=12, errors=0), **A** = the acceptance test
over `testdata/acceptance`.

## P0 items

### P0-01 — Candidate identity is structural, not heuristic

- `ScanFinding::key()` returns a public `FindingKey` (rule id, rule version,
  sorted sites, summary).
- `Dataset` stores `finding_keys: Map[CandidateId, FindingKey]` while it builds
  candidates and exposes `Dataset::finding_key`.
- `evidence::enrich` indexes the scan by `FindingKey` and looks a candidate up
  exactly; `finding_for` and its similarity heuristic are deleted.
- Validation: **T** `evidence_wbtest.mbt` "two findings with equal rule,
  summary and count keep their own evidence" (equal summaries, different sites,
  separate evidence); **E** candidate/evidence ownership checks.

### P0-02 — Occurrence identity is exact

- `ScanOccurrence` carries `declaration : DeclarationId?`, resolved once per
  scan through a private `DeclarationLookup` keyed by package, file and name,
  and only for unique matches.
- `evidence::context_of(scan, index, occurrence)` requires the same declaration,
  a span equal to the candidate's span, and equal normalized text. An ambiguous
  match, a missing declaration or a missing model yields `Unknown` with its
  reason; nothing is inferred from adjacency.
- Validation: **T** "exact spans distinguish identical conditions on one line"
  (two identical conditions on one line, an assignment between them) and
  "shadowing is not treated as the same binding".

### P0-03 — Model identity is part of the atom

- `VarId` is `{index, name, model, binding_function, binding_ordinal}`; `model`
  is `Model::identity()` = `id|origin|configuration`. `Model` carries `origin`
  (the declaration reference), `configuration` (the domain policy) and an
  optional variable-binding label.
- `Model::compatible` rejects a different id, origin, configuration, domain or
  assumption set, so a formula built in one program model cannot be compared in
  another.
- `semantic` passes the declaration text as `origin` and the fixed
  `immutable_bool_parameters;max=12;budget=1000000` configuration, and maps
  bindings to domain variables directly.
- Validation: **T** `reason_wbtest.mbt` "independently created program models
  are incompatible" (two models built from the same text are distinct, their
  vars differ, and `var.model() == model.identity()`).

### P0-04 — Declaration identity end to end

- `semantic::FunctionKey` is `{ declaration : DeclarationId }`, with
  `from_declaration`, `package_path()`, `name()` and `text()`; there is no
  package/name-only key left. `SemanticIndex::build(repository, declarations)`
  matches the exact declaration kind, owner, name and file.
- `SiteRef` carries the `DeclarationId` and it is part of the candidate digest
  and JSON.
- The scan verifies `graph_belongs_to(graph, declaration, package)`; a graph
  drawn for a different declaration (for example an inherent `T::output`
  instead of the trait one) becomes failed coverage rather than evidence.
- Validation: **T** `scan_wbtest.mbt` "a drawn graph is checked against the
  requested declaration"; **T** `inventory_wbtest.mbt` "declaration identity is
  independent of display names".

### P0-05 — No claim beyond what was computed

- `value_stability` and `same_runtime_value` are `Unknown`, never `Refuted`, for
  an unstable value: "no concrete runtime value difference was established".
  `same_reaching_definition` stays `refuted` and is explicitly non-necessary.
- `predicate_equivalence` compares every condition site, not the first pair, and
  records unsupported syntax explicitly.
- Shape evidence compares the actual `if_then`/`if_else` region effects (or the
  body effects of at least two actual loops) instead of category names;
  `behavior_equivalence` is always `unknown`.
- A candidate has two judgments: `obligation_status` and
  `transformation_correctness`. The second stays `unknown` ("no transformation
  was specified") until `Dataset::set_transformation` records a rewrite, and a
  rewrite alone does not prove it.
- Validation: **T** "a complete obligation set is not transformation
  correctness"; **A** "evidence separates a proven, a blocking and an unknown
  candidate" asserts `candidates_proven: 1`, `candidates_refuted: 0`,
  `candidates_unknown: 2`, and that `transformation` is null everywhere.

### P0-06 — Bounded output is explicit

- `findings` paginates one candidate at a time, measuring
  `serialized_length(json)` (UTF-8 bytes plus the newline) **after** each item,
  and recomputes `returned` and `next_cursor` from what it emitted. A budget too
  small for one candidate returns `blocked_candidate` /
  `max_output_bytes_too_small` with a recovery hint, never an empty page.
- `inspect` applies one global node budget across the requested view and reports
  `node_budget_exhausted`, `graph_artifact_missing` or
  `entry_has_no_graph_artifact` with a recovery hint.
- Documents are serialized compactly for these commands so a byte budget means
  what it says.
- Validation: **T** "byte-limited cursors reconstruct the ordered candidate
  set", "a tiny byte budget is explicit, never a silent omission", "serialized
  length counts UTF-8 bytes and the newline" (`"é"` is 5 bytes, `"a"` is 4 with
  the newline), "inspect applies a global node budget".

### P0-07 — One identity, verified on every read

- `digest_text` is SHA-256 over UTF-8 (`@utf8.encode`), replacing FNV.
- `AnalysisConfiguration` (`analyzer_version`, `profile`, `finding_scope`,
  `depth`, rules, scope) has a content id; `dataset_id` is
  `dataset-<sha256(snapshot.id() + "|" + configuration.id())>`.
- The manifest records `dataset_id`, `source_snapshot_id` and the full
  `analysis_configuration`; every evidence record records its `dataset`; cursors
  are bound to the dataset id, so a cursor from another dataset is rejected as
  stale.
- `DatasetView::validate(full~)` checks schema, id recomputation, duplicate
  candidates, snapshot ownership, a transformation claimed without correctness,
  evidence ownership and uniqueness, `record_counts`, entry/graph references and
  the statistics. `read_dataset` validates on read and the CLI exits 4 on an
  invalid dataset; `write_dataset` refuses a non-empty output directory and
  `read_dir_map` raises instead of silently skipping.
- Validation: **T** `inventory_wbtest.mbt` "identity digests are SHA-256"
  (the `""` and `"abc"` vectors); **T** `dataset_wbtest.mbt` "dataset, source and
  configuration identities are distinct" and `validate` clean on a fresh
  dataset; **E** the identity/ownership/count checks over every artifact.

## P1 items

### P1-01 — Selected scope means selected declarations

- `SelectedScope::contains_declaration`; a finding is in scope only when **every**
  occurrence's declaration is a selected entry. The dead entry-level reporting
  path was removed.
- Validation: **T** `scan_wbtest.mbt` "selected reporting respects function-level
  scope" (a function-level selection excludes a callee-only finding) and
  "selected reporting does not restrict dependency resolution".

### P1-02 — Duplicate declarations are keyed structurally

- Duplicate detection uses `Map[DeclarationId, Unit]` over the structured
  identity (package, file, kind, owner, name, position), not a display string.
- Validation: **T** `inventory_wbtest.mbt` "declaration identity is independent
  of display names".

### P1-03 — Regression corpus and honest measurement

- New tests for the review's counterexamples:
  `src/evidence/evidence_wbtest.mbt` (4), `src/reason/reason_wbtest.mbt`
  (model identity), `src/inventory/inventory_wbtest.mbt` (SHA-256 vectors),
  `src/dataset/dataset_wbtest.mbt` (identity, pagination, UTF-8 byte length,
  node budget), `src/scan/scan_wbtest.mbt` (function-level scope, declaration
  ownership of a graph).
- New independent negative corpus `testdata/acceptance/negative`: six functions
  that a text-only rewrite would collapse (assigned value, shadowed binding,
  loop join, intervening call, opaque predicate, divergent regions). A scan
  yields `candidates_proven: 0`, `candidates_unknown: 7`; the acceptance test
  "the negative corpus proves no rewrite" asserts it, and the corpus is now an
  evaluation artifact.
- Baseline comparison is real, not `NOT_RUN`: the published v0.0.3 binary was
  built from a worktree at the baseline commit and run with the same flags on
  the same inputs.

  | Workload | v0.0.3 | v0.0.4 | Difference |
  | --- | --- | --- | --- |
  | fixture `semantics`, 8 entries | 13,594 B | 13,594 B | producer fields only |
  | self `walk`, 15 entries | 60,983 B | 60,983 B | producer fields only |

  `evaluation/validate.mbtx` enforces the equality line by line, so a later
  drift in the structural rules fails the check instead of passing silently.
- `evaluation/validate.mbtx` now **exits 1** on any error, validates the new
  dataset schema (identity formats, configuration/analyzer agreement, evidence
  ownership, transformation consistency, counts and statistics) and verifies
  `evaluation/hashes.json`, which records the SHA-256 and byte length of all 11
  artifacts and 78 tool and fixture sources. `evaluation/README.md` documents
  the workloads, the adjudication rules and the exact reproduction commands.

## Final checks

| Check | Result |
| --- | --- |
| `moon fmt` | clean |
| `moon check --target all --deny-warn` | exit 0, no warnings |
| `moon check --target js` / `wasm` / `wasm-gc` / `native` | exit 0 each |
| `moon test --deny-warn` | 161 passed, 0 failed |
| `moonx run evaluation/validate.mbtx` | checked=12, errors=0 |
| `moon info` | **NOT_RUN** — sandbox refuses the process spawn |
| MoonBit Core / Floating workloads | **NOT_RUN** — no pinned checkout |

## Workspace archive

`rille-v0.0.4-review1-workspace.zip` holds every git-tracked file **and the
`.git` directory**, so the release can be reviewed as a diff rather than as a
snapshot: unpack it and run
`git diff a8d0b0f71c9e38b2ab4b1f99cfdf0540d1f8c6f8 HEAD`, `git log`, or
`git show <commit>` directly.

- `SHA256SUMS` inside the archive lists one `sha256  path` line for every
  tracked file and every `.git` file, with the baseline commit as a comment
  header, so `sha256sum -c SHA256SUMS` verifies an unpacked tree.
- Names are UTF-8 (general-purpose flag bit 11) with no NUL bytes, entries are
  stored uncompressed, and every local header, central-directory record and
  CRC-32 was re-read and checked after writing.
- Transient git files (`index.lock`, `HEAD.lock`, `gc.pid`, `shallow.lock`) are
  excluded, and the worktree used to build the v0.0.3 baseline was pruned first,
  so the archive holds exactly one worktree.
- The archive's own SHA-256 is in `rille-v0.0.4-review1-workspace.zip.sha256`.
