# Verification: the motivating example on released 0.0.4

This records what the *published* v0.0.4 analyzer (`ec895ad`) reports on
`docs/examples/motivating`, and what each output does not establish. The raw
responses are in this directory.

## Environment

| Item | Value |
| --- | --- |
| Analyzer | `rille 0.0.4`, built from the release worktree at `ec895ad` |
| Toolchain | `moon 0.1.20261126 (ccd306a)`, `moonc v1.0.0-rc1+3c0520448` |
| Module | `example/motivating`, source `src`, target `native` |
| Fixture tests | `moon test` in `docs/examples/motivating`: 2 passed, 0 failed |
| Module commit reported | `940132e` — the *containing* checkout, because the fixture lives inside the rille repository; it is not the fixture's own history |

The analyzer was run from the release worktree, not from the v0.0.5 tree:

```bash
moon run src/cmd/rille -- version
# rille 0.0.4 (commit unknown: not embedded: built from a source checkout)
```

## 1. Scan the module

```bash
moon run src/cmd/rille -- scan \
  --module /abs/docs/examples/motivating --target native --profile evidence \
  --out /abs/analysis/motivating
```

Exit 0. The stdout of a released `scan --out` is the whole `rille.scan/1`
manifest (about 16 KB here); it reports
`dataset_id: dataset-92134158ee5f66c9b8f796cd7080b3e647e0c59c09f2ba78a432707d566abb5f`
and `analysis_key: analysis-…`. Nothing in this document depends on the manifest
prefix; the dataset itself is what the next commands read.

## 2. List the candidates

```bash
moon run src/cmd/rille -- findings --db /abs/analysis/motivating \
  --limit 10 --max-output-bytes 16384
```

Exit 0, 2 candidates (`verification/findings.json`):

| Candidate | Rule | Summary | Occurrences | Files (as reported) |
| --- | --- | --- | --- | --- |
| `cand-922f1dd1…` | `structural/repeated_condition_text` | condition `` `alpha_flag && beta_flag` `` repeats in `repeated` | 2 | `src/example.mbt`, `src/example.mbt` |
| `cand-9a45ec49…` | `structural/repeated_condition_text` | condition `` `enabled && alpha_flag` `` repeats in `state_changes` | 2 | `src/example.mbt`, `src/example.mbt` |

This is exactly the observed 0.0.4 limitation the v0.0.5 compact projection
fixes: the same file is listed twice, `packages` is `["",""]` for the root
package, and the response carries no line for either occurrence.

## 3. Read the atomic evidence

```bash
moon run src/cmd/rille -- inspect --db /abs/analysis/motivating \
  --id cand-922f1dd1… --view evidence --max-output-bytes 16384
moon run src/cmd/rille -- inspect --db /abs/analysis/motivating \
  --id cand-9a45ec49… --view evidence --max-output-bytes 16384
```

Both exit 0 (14,402 and 16,154 bytes; `verification/evidence-repeated.json` and
`verification/evidence-state-changes.json`). The propositions, in the order the
analyzer reports them:

| Proposition | `repeated` | `state_changes` |
| --- | --- | --- |
| `same_condition_text` | proven | proven |
| `same_lexical_bindings` | proven | proven |
| `same_reaching_definition` | proven | **refuted** |
| `value_stability` | proven | unknown |
| `same_region_kind` | proven | proven |
| `region_compatibility` | unknown | unknown |
| `same_runtime_value` | unknown | unknown |
| `predicate_equivalence` | proven | unknown |
| `unsupported_semantics` | — | unknown |

The first candidate is the strongest case 0.0.4 can make: the condition text,
the lexical bindings, the reaching definition, value stability and finite-model
predicate equivalence are all proven. It still reports
`obligation_status: unknown`, because `same_runtime_value` is unknown and no
transformation was named. The second candidate is refuted where it matters:
the value reaching the second test is a different definition, and
`predicate_equivalence` cannot be established.

What the evidence does **not** say:

- It is not a proof of the rewrite. `repeated_rewrite` happens to equal
  `repeated` on the four possible inputs, and that is established by the
  exhaustive test in the module, not by the analyzer.
- It is not a performance claim. Nothing here measures time, allocation or
  memory.
- The finite Boolean model covers the two `Bool` parameters and the supported
  connectives only; `unsupported_semantics: unknown` in the second candidate is
  the analyzer saying so.

## 4. Look at the local decisions

```bash
moon run src/cmd/rille -- graph --module /abs/docs/examples/motivating \
  --package "" --entry repeated --format tests
moon run src/cmd/rille -- graph --module /abs/docs/examples/motivating \
  --package "" --entry state_changes --format tests
```

```text
T1	if	src/example.mbt:11	alpha_flag && beta_flag	repeated
T2	if	src/example.mbt:14	alpha_flag && beta_flag	repeated

T1	if	src/example.mbt:25	enabled && alpha_flag	state_changes
T2	if	src/example.mbt:29	enabled && alpha_flag	state_changes
```

Same shape, same text, different behavior. The graph says where the tests are;
only the source says what changed between them.

## 5. The oracle

```bash
cd docs/examples/motivating && moon test
# Total tests: 2, passed: 2, failed: 0.
```

- `repeated` vs `repeated_rewrite` on all four inputs: equal.
- `state_changes` on all four inputs: 1, 0, 3, 0. The rewrite returns 0 for
  `(true, false)` where the original returns 1, so the rewrite is wrong there.

The test is an oracle for these total finite `Bool` functions on this target.
It is not a proof about other inputs, other types or other targets.

## Not run here

- A scan of a pinned `moonbitlang/core` checkout: not available offline; the
  reference workload is `NOT_RUN`.
- A paired benchmark: no performance claim is made, so none was run.
- Host policy enforcement: the released binary was run through `moon run` from a
  release worktree, not through `moonx --experimental-policy`; the policy files
  are the ones the published executable expects, and enforcing them here was
  `NOT_RUN`.
