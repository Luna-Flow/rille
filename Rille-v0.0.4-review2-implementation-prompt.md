# Rille v0.0.4 — Review Round 2: executable implementation instructions

Base workspace: `25942d37bb1c08bf70abedeec1c9e6e789eebd35` (branch `release/v0.0.4`).

This document is the implementation task, not a request for another design proposal.
Execute stages in order. After each stage compile and run the focused tests, then
commit. If a tool is unavailable record `NOT_RUN`, not `PASS`. Do not push, merge or
release.

## Ground rules

**Do not add:** detectors, SMT, full SSA, a database, a new parser, automatic
rewriting, or unrelated refactors.

**Preserve:** the five existing structural rules; the legacy `rille.graph/1` and
`rille.audit/1` outputs; repository/package/file/function scan selection and
full-module resolution.

**Dataset format:** the new persistent dataset format is not released; it is
acceptable to bump it to `rille.analysis/2` rather than support the defective draft
format. Update readers, writer, tests, fixtures, docs and skill together. Reject old
draft datasets explicitly.

**Status of the snippets:** every snippet below is an implementation sketch using
existing types and operations, not precompiled MoonBit code. Adapt constructor
syntax and package imports to the actual compiler; do not copy invented APIs
blindly. Implement small pure helpers and test them. Keep filesystem IO in
`cmd/rille`. Do not introduce cyclic package dependencies.

**Evidence rules that bind every stage:** never claim a transformation is correct
without a named transformation and complete obligations; never equate different
reaching definitions with different runtime values; never let a display name,
summary or count stand in for an identity. A test that passes before its fix is not
evidence of a reproduced defect; say so explicitly.

---

## Stage 0 — Freeze and reproduce

1. Verify `git rev-parse HEAD`; record the actual base, dirty state, `moon` version,
   targets and dependency versions. Preserve existing archive and test evidence.
   Never overwrite baseline results.
2. Run the existing tests and save logs. Read `review-round-1.md` but verify the
   code, not just the report. Use `rg` to locate every call site before changing a
   constructor. The affected packages are `inventory`, `scan`, `dataset`, `reason`,
   `semantic`, `evidence` and `cmd/rille`.
3. Add failing regression tests before fixes where practical. Assert exact IDs,
   selected records, judgments and data — not substrings such as
   `contains("proven")`. A test that passes before the fix is not evidence of a
   reproduced defect; explain the distinction.

---

## Stage 1 — Source and configuration identity (Round 2 P0-03)

Files: `src/inventory/repository.mbt`, `src/cmd/rille/files.mbt`,
`src/inventory/build.mbt`, `src/dataset/build.mbt`, `src/dataset/model.mbt`,
`src/dataset/json.mbt`.

Current defect: `snapshot_digest(scan)` covers inventory file paths/digests but not
all configuration; `AnalysisConfiguration::id` concatenates successive arrays
without recording their boundaries and only records the analyzer version. A
stronger hash over incomplete or ambiguous input is not a fix.

### 1.1 Capture the inputs at the point of reading

Extend the pure `Repository` (or an immutable input manifest held by it), not the
dataset writer, to retain configuration inputs as read. In `repository_from_disk`,
`moon_mod` is already available; retain its exact text digest. In the `moon.pkg`
branch, capture the digest before parsing and preserve `Missing`/`Unreadable`/
`Invalid` status. Retain paths relative to the module root. Do not re-read files
later to calculate a digest; use exactly the inputs used to construct the
workspace. Pure fixture constructors must provide equivalent explicit configuration
inputs; no fake disk digest. If using a synthetic repository, serialize its
effective configuration explicitly and label its origin `synthetic`.

Suggested record (names may follow existing convention):

```
InputRecord { relative_path, kind: ModuleConfig | PackageConfig | Source,
              state: Read(digest) | Missing | Unreadable | Invalid(digest),
              target_condition, target_unknown }
SourceInputManifest { format_version, module_name, source_dir, target,
                      sorted_inputs, discovery_status }
```

Include all module inputs read by the analyzer, including inputs outside selected
entry scope that affect resolution. Include module/source-dir, packages (even
empty), effective imports and target selection (raw config digest is acceptable for
real files), source path/content, explicit missing/unreadable/unknown status and
discovery failures. Sort maps and file lists; never hash absolute machine paths or
unstable exception text as if it were portable identity. Preserve error text
separately as diagnostics. Incomplete manifests must be marked incomplete; do not
assert equivalence of inaccessible inputs. No second filesystem read. Do not call
Git to derive a source digest: HEAD is provenance, not content identity.

### 1.2 Use one canonical encoding implementation

Do not use `Map` iteration or arbitrary JSON object `stringify` as a canonical
serialization contract. Use tagged fixed-order arrays, or a small length-framed
encoding with explicit field/list boundaries. Example in language-neutral notation:

```
atom(s)        = utf8_byte_length(s) + ':' + utf8(s)
list(tag, xs)  = atom(tag) + atom(decimal(count(xs))) + concat(xs)
input(r)       = list('input/v1', [atom(path), atom(kind), atom(state),
                                   atom(digest_or_empty), encode_target_condition(...)])
source_id      = 'snapshot-' + SHA256(list('source/v2', [atom(module), atom(source_dir),
                                 atom(target), encode_discovery_status(...),
                                 list('inputs', sorted_input_encodings)]))
```

Use `@inventory.digest_text` (already SHA-256) for text encodings. Include counts and
tags for every list and variant. Encode `None` distinctly from `Some("")`. Reuse
existing `@inventory.compare_declaration_id` for declaration sorting. Exact
structured equality remains the authority in memory; do not replace `Eq` with hash
equality. Detect duplicate serialized keys that encode unequal records and fail
rather than overwrite.

`AnalysisConfigurationId` must cover schema version, analyzer version and build
provenance, target, depth, profile, finding scope, ordered rule IDs and
versions/configurations, semantic model version and limits, and exact selected
declaration IDs (not `reference()` text). Encode package/file/entry selectors as
distinct tagged lists; normalize set-like fields but preserve order for ordered
rules. Record the full analyzer commit and preferably a verified build/source
digest; unknown build must remain unknown. Do not assume that identical version
strings or dirty checkout HEADs identify identical binaries. For unknown build
provenance, explicitly disallow claims of cross-build equivalence/reuse; still
allow querying one verified persisted artifact set (see Stage 4). Do not silently
assign a known commit. Keep source/config IDs computed from stored inputs; the
validator must call the same canonical encoder on decoded records.

### Tests S1

Change only: `moon.pkg` import, only target condition, only `moon.mod`, only source
content, target, profile, rule version, analyzer build stamp, selected scope — the
relevant IDs must change. Reverse package and file discovery order — IDs remain
equal. Change a package list to a file list with the same strings — config IDs
differ. Missing vs empty readable file — differ. Same exact inputs and known build —
equal. No path separator or Unicode ambiguity. Test both the fixture constructor and
the real `repository_from_disk` path.

---

## Stage 2 — One declaration/entry identity from scan to graph (P0-02, P1-01)

Files: `src/scan/scan.mbt`, `src/dataset/{model,build,json,query}.mbt`,
`src/evidence/evidence.mbt`.

`EntryId` currently stores package/name/depth; `occurrence_key` ignores depth;
`EntryRef::text`, graph filenames and `context_of` use display text. Replace **all**
of these uses, not just the query reader.

Use the existing `@inventory.DeclarationId` (package, file, kind, owner, name, start
line/column) as the declaration identity. Prefer a single entry type owned by
`scan` (`dataset` may wrap it or use an alias). Do not create another independently
reconstructed weaker identity.

```moonbit
// Sketch; derive/accessor syntax should follow current project.
#derive(Eq, Hash, Debug)
pub struct EntryId {
  declaration : @inventory.DeclarationId
  depth : Int32
}
```

`entry_identity(declaration, depth)` constructs from `declaration.id()` directly.
Package/name/text are derived for display only. Preserve `graph_belongs_to` exact
root-span + package/name validation. If `Resolver` cannot select a specific
declaration, emit `Failed`/`Ambiguous` with its exact ID; do not draw the inherent
method for a trait-impl entry. Do not redesign `Resolver` to enable new resolution
modes this round.

Use structured occurrence identity (`EntryId`, `NodeId`) in `merge_finding`. Include
exact declaration ownership in structural site keys; if ownership is unknown, keep
the observation tied to its entry/occurrence instead of collapsing it into another
declaration's evidence. Keep grouped context boundaries when aggregating. Retain the
existing `finding_key` association; never match by rule/summary/count or by display
names.

Serialize an exact entry object plus `entry_id = SHA256(canonical_entry)`; keep
display separately. `GraphArtifactId` can be derived from `(source_id, config_id,
EntryId)` with tagged framing. Persist graph references only for entries with
graphs. Use `graphs/<graph_artifact_id>.json`, not `hash(entry.id.text())`. Wrap the
stored graph with exact entry identity, source/config IDs and the graph payload; the
legacy graph CLI output remains `rille.graph/1`. Build a direct map once:

```
entry_by_id : Map[EntryId, ScannedEntry]
graph_ref_by_entry : Map[EntryId, GraphArtifactRef]

context_of(entry_by_id, index, occurrence):
    entry = entry_by_id.get(occurrence.entry()) or Unknown
    graph = entry.graph() or Unknown
    node  = graph.node(occurrence.node()) or Unknown
    verify node site/span/owner against occurrence; else Unknown + diagnostic
    find exact semantic condition in exact declaration
```

For evidence construction, index entries once at the start of `enrich`; do not scan
every entry for every occurrence. Similarly `Dataset::candidate_index` should use an
ID-to-position map if called repeatedly. `GraphIndex`, `FindingKey`, `DeclarationId`
remain immutable identity sources. Defensively copy mutable arrays on
construction/access where needed.

Graph excerpt: `graph_excerpt` currently mutates a `Json::Object`'s map to filter
edges. Construct a new map; copy every non-edge field, then replace edges with a new
array. Never modify the input object or a child map shared with it. Expose omitted
edges/count as needed. A complete graph must never be overwritten with an excerpt.

### Tests S2

Two packages each with `f`; two different declarations with the same display name;
two `EntryId`s for one declaration at depth 0 and 1 (pure unit fixture acceptable
even though the CLI chooses one depth); a failed ambiguous declaration retained;
different graph refs and no map overwrite; occurrence lookup obtains exactly the
intended node and span. Use the same `NodeId` string in two different graphs.
Replace one graph with another in the negative corpus. Call `inspect` twice;
serialize the original graph before/after and assert equality. Function-selected
findings exclude same-file callees unless reachable mode is requested.

---

## Stage 3 — Model ownership and conservative atomic evidence (P0-01, P0-05)

Files: `src/reason/reason.mbt`, `src/semantic/semantic.mbt`,
`src/evidence/evidence.mbt`, `src/dataset/{model,attach,json}.mbt`.

### 3.1 Do not create a `reason` → `semantic`/`dataset` dependency

The `reason` package is independent. Implement a small structured identity in
`reason`, with an owned canonical declaration encoding supplied by `semantic`. No
dependency on `semantic`, `dataset` or the parser. Example:

```
ModelIdentity = Program { source_snapshot_id, target,
                          exact_declaration_encoding, kind, semantic_version,
                          max_variables, evaluation_budget, assumptions,
                          ordered_binding_domain }
              | Abstract { explicit_namespace, kind, domain, assumptions, limits }
VarId = { model_identity, binding_function, binding_ordinal, index, name }
```

Use structural equality. Domain descriptors are primitive binding IDs/names, not
`VarId`, to avoid a recursive identity definition. Treat `name` as display, not
ownership. Copy mutable identity arrays (including nested structures) and avoid
exposing writable fields. If a `Hash` derive is awkward, use immutable canonical
strings for complex fields with explicit framing and compare full structures in
`compatible`. Hashing is optional, not correctness. For concrete program models,
require exact binding list length, reject duplicate binding IDs/names or
incompatible variables; do not use `(-1,i)` fallback. Abstract test models may have
explicit synthetic binding IDs. Keep the enumeration algorithm unchanged.

Actual call chain:

```
run_scan -> Dataset::build(result) -> evidence.enrich(dataset,result,repository)
         -> SemanticIndex::build(repository,declarations, snapshot_id=dataset.snapshot().id())
         -> index.model(key) -> analyze(raw, snapshot_id, target)
         -> bool_domain_of(..., exact declaration, snapshot_id, target)
         -> reason.Model::new(...identity...)
```

Store snapshot/target in `SemanticIndex` at construction. Use existing
`FunctionKey::from_declaration` (already contains the exact declaration); ensure
`analyze` gets the same identity. `Model::compatible` must compare full model
identity, domain and assumptions; formula validation must reject atoms from another
model even when index/name are equal. Proof output contains the exact model
reference and assumptions. Do not infer program correspondence across models. No
renaming API is needed this release. If a model cannot be trusted (unknown origin or
unsupported binding), return `Unknown` at the program boundary; abstract finite
reasoning may still be used explicitly as abstract reasoning.

### Tests S3a

Create two identical-looking functions in snapshots S0/S1; same display name and
binding ordinals, different source ID ⇒ models incompatible and foreign atom
rejected. Also vary target, declaration, kind, semantic configuration, assumptions
and binding domain. The same concrete model reconstructed from the same valid inputs
may compare equal. Mutate constructor input arrays and accessor copies; identity and
evaluation unchanged. An independent evaluator checks all assignments for supported
formulas; no proof on exhausted budget or foreign atom. Preserve `reason_wbtest`
cases.

### 3.2 Use honest proposition names and explicit proof premises

In `repeated_condition_evidence`, the existing `regions_same` only compares region
kind. The following replacement is intentional:

```
same_region_kind:
  any missing region          -> Unknown
  all known kinds equal       -> Proven(exact enum equality)
  known unequal kinds         -> Refuted(enum mismatch)
region_compatibility          -> Unknown("kind equality does not establish
                                  execution frequency/control dependence")
```

Do not turn string `"unknown" == "unknown"` into a proof. Different region kinds
alone do not refute all possible valid transformations. Do not mark these
observational facts as rewrite obligations unless a specified transformation
requires them.

For arbitrary conditions, delete the `bindings_same && reaching_same && stable ⇒
same_runtime_value Proven` inference. The binding facts describe references, not
full expression semantics. Keep `same_binding`, `same_reaching_definition` and
explicitly scoped value-stability observations. Different reaching definitions are
**not** concrete unequal values. For this release, leave `same_runtime_value`
`Unknown` unless all compared condition expressions were successfully projected
into the same validated pure immutable `Bool` domain and equivalence has been
independently checked in that domain. It is simplest to always leave
`same_runtime_value` `Unknown` and expose the scoped `predicate_equivalence`
separately — prefer this simpler option. No need to implement a second proof engine.

Never infer purity from empty bindings, equal text or no visible calls.
`all_stable([])` is not evidence for an opaque expression. Check that every
referenced binding is known and all relevant expressions supported before any
stability claim; if no semantic fact exists, return `Unknown`. Unknown
operations/calls/aliasing and unsupported control flow do not become Boolean atoms.
`Bool` parameter projection must not treat unresolved or shadowed type names as
proven builtin types; if the supported domain cannot be established, leave
`Unknown`. Limit claims to the existing explicitly validated subset. Equal effect
category sets establish only `same_effect_kinds`; do not prove equal effects, order,
allocation, termination, or safe merge. Top/unknown summaries are not precision
evidence. For branch shape use actual then and else regions; if the mapping is
ambiguous, `Unknown`.

Check every relevant condition in a candidate, not just the first two. Compare the
reference formula to all others within a verified same model/group (sufficient by
transitivity for equivalence); preserve occurrence context. If models differ do not
compare across them; attach separate group evidence or conservative `Unknown`. For
the group result: a concrete valid counterexample to the stated universal
proposition ⇒ `Refuted`; otherwise any missing/unknown comparison ⇒ `Unknown`; only
all required comparisons established ⇒ `Proven`. Record which pair/valuation was
checked, the assumptions and the assignment count. Do not conflate local
atom/proposition refutation with refutation of a rewrite.

### 3.3 No fake rewrite contracts

There is no concrete transformation implementation in v0.0.4. Keep all candidate
`transformation_correctness` `Unknown`. For candidates with no explicit
transformation, set `obligation_status` `Unknown` (or explicit `NotApplicable` if the
schema consistently supports it); do not aggregate unrelated observational facts
into a purported complete contract. Expose counts of proven/refuted/unknown atomic
claims separately. Remove or clearly deprecate the ambiguous `correctness` alias in
the new dataset schema. Retain compatibility only for legacy graph/audit outputs. A
future rewrite contract would require a named transformation, full required
obligation IDs, model/snapshot, and independent evidence for every obligation. Do
not implement it here. Evidence records with unknown provenance may not become
proven program claims.

### Tests S3b

- Stable pure immutable `Bool` conditions: `predicate_equivalence` `Proven` under
  the model; no transformation proof.
- `if flag { ... }; flag = ...; if flag { ... }`: reaching definitions differ;
  runtime value `Unknown` (the assignment could be identity).
- Repeated opaque call, e.g. `if probe() { ... }; if probe() { ... }`: no
  runtime-value proof, no purity proof, even with zero bindings.
- Shadowing and same-line repeated conditions: exact distinct anchors, no
  cross-binding claim.
- Three conditions, first two equivalent and third different/unsupported: cannot
  claim all equivalent.
- Two independent `if` regions with the same kind: only `same_region_kind` `Proven`,
  `region_compatibility` `Unknown`.
- Unknown effects on both branches: no effect-preservation proof.
- Missing semantic model or unmatched condition: `Unknown`, with a diagnostic; never
  silently omit required evidence.
- `HashMap` grow-check anti-rewrite fixture: do not claim moving the growth check is
  correct; no need to solve heap semantics.

Compile and run focused semantic/reason/evidence tests before touching the
persistence layer.

---

## Stage 4 — Persist exact artifacts and validate them (P0-04)

Files: `src/dataset/{model,build,json,query,attach}.mbt`,
`src/cmd/rille/dataset.mbt`, `evaluation/validate.mbtx`.

Use two stages of identity: source/config determine the analysis key; final
serialized artifacts determine the persisted dataset revision. Avoid a circular hash
(a file containing `DatasetId` must not be used to compute that same `DatasetId`).
Existing candidate IDs can remain source-scoped and rule/site/proposition based;
evidence/occurrences must retain exact analysis ownership. Do not let serialized
digest equality substitute for exact key equality when constructing candidate maps.
Concrete non-circular writer design:

```
S = canonical source-input identity
A = canonical analysis-configuration identity
K = H(tag('analysis-key/v2'), S, A)

payloads = serialize all inventory/declaration/entry/candidate/diagnostic/
           statistics/graph/evidence records using S,A,K (NOT final D)
refs     = sort by relative path [ { path, kind, owner, byte_length,
                                    sha256(exact UTF8 file bytes), record_count } ]
D        = H(tag('dataset/v2'), K, canonical(refs))
manifest = { schema, S, source_inputs, A, configuration, K, D,
             refs, producer, counts, completion_status }
```

The manifest itself is not included in its own artifact hash list. Include every
required file, including empty JSONL files. If raw candidate totals cannot be
recomputed from deduplicated records, retain per-entry raw finding event records or
per-rule raw counts with explicit semantics and checks; do not claim that
deduplicated occurrences equal raw rule executions. Distinguish data integrity from
external source truth: an internally consistent manifest is not proof that the
recorded source/build was genuine. Record unknown provenance honestly. Content-bound
`D` ensures cursors identify the actual output set even when source/config are the
same but payloads differ. Unknown analyzer build provenance still prevents claiming
equivalence between builds.

### 4.1 Manifest and record layout

Example shape (adapt names consistently, not a second parallel format):

```json
{
  "schema": "rille.analysis/2",
  "source_snapshot_id": "snapshot-...",
  "source_inputs": {},
  "analysis_configuration": {},
  "analysis_key": "analysis-...",
  "dataset_id": "dataset-...",
  "artifacts": [
    {"path":"entries.jsonl","kind":"entries","sha256":"...","bytes":120,"records":1},
    {"path":"graphs/g-abc.json","kind":"graph","owner":"entry-abc","sha256":"...","bytes":900},
    {"path":"evidence/c-abc.jsonl","kind":"evidence","owner":"cand-abc","sha256":"...","records":0,"bytes":0}
  ],
  "record_counts": {},
  "completion_status": "complete"
}
```

Do not place unvalidated user-supplied paths directly in filesystem reads. Only allow
fixed metadata names or normalized relative paths generated from validated IDs;
reject absolute paths, `..`, duplicate paths and invalid references. Keep the
fresh-output-directory requirement in `write_dataset`. Generate all payloads and the
manifest before writing; write the manifest last so interrupted writes cannot
masquerade as complete datasets. A failed write must leave no valid manifest. No
automatic deletion of existing user data. If atomic rename is supported, use a
temporary file for the manifest and finalize; otherwise a missing/truncated manifest
must fail validation. Do not require filesystem APIs unavailable on WASM.

### 4.2 Decode strictly, then validate references

Current `DatasetView::validate(full~)` and helpers use fallback values for absent
fields. For required data, replace with `require_string`, `require_int`,
`require_array` etc. (or typed JSON decoders). Reject wrong types, negative counts,
duplicate IDs and missing mandatory fields; do not transform invalid data into
default empty values. Keep optional field handling separate. Use explicit check
modes:

```
validate_metadata(manifest, loaded_metadata):
    require supported schema and completion marker
    decode exact source input manifest, configuration, artifact refs
    recompute S, A, K, D using shared canonical encoding
    validate unique refs, paths, metadata hashes and sizes
    validate declaration/entry/candidate IDs and metadata ownership
    check counts for the loaded metadata records

validate_artifact(ref, bytes):
    check actual byte size and sha256
    strictly decode expected schema
    check owner and analysis key
    check all internal unique IDs/references

validate_full(...):
    validate_metadata(...)
    read/validate every listed artifact, reject unexpected managed artifacts
    check all graph/evidence/entry/candidate cross-references
    derive every statistic from authoritative records and compare
```

Full validation must reject a missing graph for an entry that declares one, a
missing evidence file in evidence profile even if its expected record count is zero,
an extra graph or evidence file, duplicate artifact IDs, an evidence record
referencing the wrong candidate, graph entry/declaration/depth mismatch, duplicate
graph node IDs, missing edge target and missing occurrence node, mismatched
occurrence site/span/owner. Structural-only mode must distinguish `NotRequested`
evidence from `Available([])` evidence and `Missing`/`Corrupt` evidence. For
evidence ownership, verify the specific artifact owner **and** every record's
owner/model/source key. Verify record count from decoded JSONL, not from manifest
text alone. Check that all transformation judgments remain `Unknown` in this
release. Recompute statistics including complete/partial/failed/not_run and
evidence states. Preserve failure and unknown counts. Never suppress validation
exceptions to print an empty result.

A full validator is a separate operation from a metadata-only query. Expose
`rille validate --db PATH` (or an existing validation entry point if available);
nonzero exit on any validation error. `findings` validates metadata only; `inspect`
validates metadata plus fetched artifacts. A lazy query MUST NOT claim full
validation of unread payloads. Make the validation scope explicit in documentation
or response metadata. The release acceptance harness must run full validation on
every stored dataset.

### Tests S4 (mutation tests)

Generate one small valid evidence dataset containing two graph artifacts and at
least two candidates; assert the full validator passes. Clone the baseline per test
and modify one thing. Delete evidence (including a valid empty file); delete graph;
swap graph files; modify graph payload; replace node ref; duplicate candidate or
node; corrupt JSONL; edit config without recomputing its ID; edit source manifest;
change count/statistics; insert an extra managed artifact; set
`transformation_correctness` `Proven`; path traversal. Tests for reference and count
integrity must include cases that recompute outer checksums after tampering, so a
hash mismatch alone does not mask a missing semantic validation. No mutation should
silently become an empty successful query. `validate` exits nonzero. Simulate an
interrupted write by omitting the manifest.

---

## Stage 5 — Byte-bounded, actually lazy queries (P0-06, P1-01)

Files: `src/dataset/query.mbt`, `src/cmd/rille/dataset.mbt`, relevant args/tests.

### 5.1 One output budget contract

`serialized_length` already uses `@utf8.encode(json.stringify()).length() + 1`; keep
this exact serialization contract and have the CLI use the same compact
serialization plus newline. Reject invalid nonpositive budget/limit/`max_nodes`
values during argument validation; do not treat `<= 0` as unlimited. Add
`DatasetError::BudgetTooSmall` (or reuse a precise existing error) and translate it
to a nonzero CLI error, no stdout JSON. Document that stderr diagnostics are not part
of the successful stdout byte budget. Never emit a successful JSON document
exceeding the budget.

Replace the current incremental mutation/truncation branches in `findings` with a
pure page builder. The candidate list may contain large occurrence arrays; use a
bounded compact summary with ID, rule, location, counts and judgment, not all
occurrence details. Keep full metadata available through `inspect` or explicit
artifact access. Sort deterministically by stable key then exact candidate ID. The
cursor binds `D`, the canonical filter (including field tags and `None`/`Some`), the
sort/projection version, and the offset. Reject out-of-range, negative, overflow and
stale cursors. Limit is a maximum item count, not part of candidate identity;
changing the limit is okay if ordering/filter are unchanged.

```
items = filtered_sorted_metadata
start = decode_cursor_or_zero(D, filter, sort_version)
assert 0 <= start <= len(items)
n = min(limit, len(items) - start)

make_page(n):
    next = start + n
    return { ..., returned:n, total:len(items), offset:start,
             candidates:items[start:next], truncated:next<len(items),
             next_cursor: cursor(D,filter,sort,next) if next<len(items) }

while n >= 0:
    response = make_page(n)   // construct a fresh object; no stale cursor
    if fits(response):
        if n == 0 && start < len(items): raise BudgetTooSmall(blocked_candidate)
        return response
    n -= 1
raise BudgetTooSmall
```

This simple bounded loop is acceptable for small page limits; do not introduce
binary search unless monotonic size has been justified (cursor presence can change
size). Set a reasonable documented maximum limit. Use subtraction before addition to
avoid `Int` overflow. Empty pages go through the same `fits` check. A successful
non-final page always advances the cursor. If a single candidate cannot fit, report
its ID in stderr and let the caller raise the budget; never skip it. Add a final
defensive serialization check before returning any success.

### 5.2 Inspect only what is requested

`read_dataset(full=true)` loads every graph and evidence file before `inspect`.
Remove this from the query path; keep it only for full validation. Add an artifact
loader at the CLI boundary passed to pure query logic, or split query into a pure
plan plus IO plus pure rendering. Choose the latter if MoonBit error-raising callback
types complicate the former:

```
metadata = read_and_validate_metadata(db)
plan = plan_inspect(metadata, candidate_id, view, optional_occurrence_selector)
    summary:  no graph/evidence file
    evidence: only this candidate's evidence ref
    graph:    only selected candidate occurrence graph refs
for ref in plan.refs:
    payload = read_exact_artifact(db, ref.path)
    validate_artifact(ref, payload)
render_inspect(metadata, plan, loaded_artifacts, budgets)
```

Use maps built once from exact IDs. No directory-wide `read_dir_map` in `findings` or
`inspect`. For graph mode prefer an explicit occurrence selector (or a deterministic
default subset), so a highly repeated callee cannot force loading thousands of
graphs. Deduplicate artifact reads; count actual read operations and bytes in a test
instrumentation callback. Respect the global node budget across excerpts, not per
occurrence. A graph excerpt must not mutate the source JSON and must expose omitted
nodes/edges/occurrences. Provide explicit recovery: occurrence ID or stable index and
a subsequent `inspect` command, or a documented continuation cursor. The evidence
view must be bounded by actual evidence records; do not call
`truncate_to_bytes(..., "graphs")` on an evidence-only response. Apply the same
byte-fitting helper to summary/evidence/graph and metadata errors; if the minimal
valid response cannot fit, return a nonzero error. Never hide missing artifacts
behind truncation. For an omitted artifact not loaded, label it omitted/not checked,
not missing.

### Tests S5

Create N candidates with variable sizes including CJK/emoji; for multiple budgets and
limits follow every cursor until exhausted and compare the concatenated ordered IDs
against the unbounded reference (no omissions, duplicates or infinite loops). Check
the actual UTF-8 stdout length for every success including empty/final pages. Tiny
budget: nonzero error, empty stdout. Different scope/profile/output dataset/filter/
sort cursor rejected. Offset overflow rejected. Test a giant single candidate. Graph
global node total `<= max_nodes`, graph input unchanged. Evidence-only response
bounded and recoverable. With two unrelated graph/evidence files, assert summary
reads zero payloads, evidence reads exactly the intended file, selected graph reads
exactly the intended file(s). An unrelated corrupt graph must not be read by a
metadata-only query, but the full validator must reject it. A requested corrupt
artifact must fail `inspect`. Record read bytes from the loader, not inferred from
the returned response length.

---

## Stage 6 — Close coverage and performance gaps without feature creep

Files: `src/inventory/build.mbt`, `src/scan/scan.mbt`, `src/evidence/evidence.mbt`,
`src/dataset/attach.mbt`.

Keep the existing selected-scope declaration filter. Inspect the actual loops before
changing; do not regress prior fixes. For duplicate declaration detection, group by
the correct resolution-name key (package, display name and applicable
owner/resolution category) using a `Map`, then process groups; merely mapping exact
`DeclarationId` does not detect ambiguous display-name collisions. Preserve
legitimate inherent-over-trait precedence and exact failed declaration records. Avoid
global pairwise comparisons. For each entry, accumulate raw rule counts and coverage
in one traversal. Build indexes once; avoid per-entry scans of the global finding
list and per-candidate linear lookup. Preserve occurrence groups, exact keys and
deterministic output order; do not sacrifice correctness for speed.

Report separate structural, resolution and semantic coverage. Graph creation success
is not semantic completeness. Record unresolved calls, unknown targets, parser
diagnostics in loaded/expanded source, unsupported syntax, model budget exhaustion.
Do not claim complete semantic coverage for a structural-only profile; label it
`NotRequested`. If a dependency cannot be read, preserve the diagnostic and mark the
appropriate coverage partial/unknown. Derive selected/requested and outcome counts
from records; distinguish inventory exclusions and scan failures. Include unexecuted
requests if any; no silent omissions. Test native/js/wasm target variants and
cross-file/package resolution with file selection. No new general control-flow
analysis.

---

## Stage 7 — Integration tests and honest measurements

1. Run `moon fmt`, `moon info`, `moon check --target all --deny-warn`, `moon test
   --deny-warn`, supported target tests (native/js/wasm/wasm-gc as appropriate), Docs
   checks. If blocked by the cloud allowlist, record the exact command/error and
   `NOT_RUN`. Do not rewrite generated interfaces manually to simulate `moon info`.
2. Re-run the actual v0.0.3 baseline, pinned source/analyzer revision, matched
   fixture and Rille scopes. Compare legacy graph/audit JSON after removing only the
   documented provenance fields. Do not use the current analyzer with the old
   command as R3. Preserve the previous 11 raw artifacts and hashes separately. Add
   full Rille repo structural/evidence scans plus package and file scans; check all
   artifacts with the full validator. Include the exact requested scope, target, rule
   configuration, source/config IDs, tool build provenance and raw counters.
3. Benchmark actual runtime and bytes: at least 3 measured repetitions when the
   environment permits, recording all samples and the backend. Compare matched scans
   (structural vs evidence) and metadata query vs inspect, cold/warm explicitly.
   Record artifact reads/bytes separately from stdout bytes. Record memory only if
   measured. Core/Floating may be `NOT_RUN` when unavailable; no fabricated data. Do
   not claim overall agent productivity based on synthetic Boolean fixtures. Token
   and strict verified-family improvements require actual independent Agent
   experiments later.
4. Update `skill/SKILL.md`, README, manual, changelog with precise schema/commands and
   capabilities. Repository/package/file/function scans and scoped evidence facts
   remain the product goal. Do not claim automatic proof of rewrites. Explain
   validation scopes and tiny-budget recovery. No new features.
5. Produce `review-round-2.md` with one row per Stage 1–6 issue: changed
   source/function, regression test name, actual command, observed result, remaining
   limitations. Include a separate list of new defects discovered and decisions not
   implemented. Do not label partial fixes closed. Archive the exact HEAD, Git
   history if permitted, build/source hashes, evaluation manifests and raw logs.
   Standard UTF-8 ZIP filenames, no NULs; `SHA256SUMS` excludes itself and lists all
   delivered regular files with normalized relative paths. Verify the archive after
   creation. Do not include credentials or unrelated local files. No
   push/merge/release.

---

## Mandatory stop conditions

Do not mark the release ready if any of these fail:

- Same display names can identify different entries/models/graphs but query or
  evidence uses display equality.
- Configuration-only changes do not affect the relevant source identity.
- A foreign program atom is accepted, an unknown/opaque expression is treated as
  pure, equal region/effect categories imply semantic equality, or any unimplemented
  transformation is `Proven`.
- The full validator accepts a malformed, incomplete or cross-linked dataset,
  including corruption with a recomputed checksum.
- A successful query exceeds the byte limit, a cursor skips records, or `inspect`
  loads unrelated payloads.
- Scope/coverage counters disagree or silently omit failures.

A blocked stage is not an instruction to fake a pass. Finish the safe subset, report
precisely what remains, and stop before claiming release readiness.
