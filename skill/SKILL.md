---
name: rille
description: "Inventory a MoonBit module, scan a repository/package/file/function scope, query bounded structural candidates, inspect semantic evidence, and repair with independent verification. Use it before reviewing, rewriting or testing a function's branches."
---

# rille

`rille` is a repository and evidence analyzer for MoonBit. It answers three
different questions, and never confuses them:

1. **What exists?** A target-aware inventory of packages, files,
   declarations, exclusions and diagnostics.
2. **What is structurally suspicious?** The five existing structural rules
   over a selected scope (repository, package, file or function).
3. **What can be established locally?** Parser-free semantic facts —
   bindings, conservative reaching definitions, execution regions, effects,
   and finite Boolean judgments — attached to a structural candidate as
   separate evidence.

A structural candidate is a hypothesis to read. It is not a verified defect,
a semantic equivalence or a safe rewrite. Only a candidate whose necessary
obligations are all `proven`, under the recorded model and assumptions, has a
proven correctness claim; `unknown` never becomes proven.

## When to use it

Use it when you need:

- the packages, files and declarations of a module for one target;
- one function's decision graph, or the tests of every entry in a scope;
- a bounded list of structural candidates, with semantic evidence for the
  ones worth reading;
- a deterministic, resumable query over a stored analysis dataset.

Do not use it for run-time values, inferred types, traits, aliasing across
functions, or general SMT. Those are outside the supported subset and stay
`unknown` or `unresolved` by design.

## Workflow

Follow this order. Each step is bounded.

```text
inventory
  -> scoped scan
  -> bounded candidate query
  -> inspect evidence
  -> inspect local graph and source
  -> formulate atomic claims
  -> independently validate
  -> rewrite
  -> rescan affected scopes
```

1. **Inventory** the module once for the target. Check the accounting: every
   discovered file is selected or excluded, and every requested entry is
   complete, partial, failed or not run.
2. **Scan a scope**, not the whole repository by default. Start with the
   package or file you are reviewing. Add an entry selector when you know the
   function.
3. **Query candidates** with `--limit` and `--max-output-bytes`. Page with
   the returned `--cursor`; do not increase the limit to "see everything".
4. **Inspect evidence** for one candidate id. Read its propositions,
   judgments, model, assumptions and method.
5. **Inspect the local graph** (`--view graph --max-nodes N`) and then the
   source at the reported `file:line`. The graph is a map, not the program.
6. **Formulate atomic claims** yourself: "the condition text is identical",
   "the referenced binding is the same", "the value is stable", "the
   predicates are equivalent". Do not merge them into one vague claim.
7. **Validate independently** against the source or a test. rille's semantic
   evidence is local and finite; it does not replace your check.
8. **Rewrite only after** every necessary obligation is proven. A refuted
   necessary obligation blocks the rewrite. An unknown one prevents claiming
   it proven.
9. **Rescan the affected scope** and compare candidate ids and evidence.

## Run

Build the linear-memory wasm executable and run it under a policy that allows
only what the command needs. From a checkout:

```sh
moon build --target wasm --release src/cmd/rille
moonrun --policy skill/policy.readonly.example.json \
  _build/wasm/release/build/cmd/rille/rille.wasm inventory --module <root>
```

Once published, the same commands run through `moonx` with the same policy.
The policy examples are:

- `skill/policy.readonly.example.json` — read the module only; no writes.
- `skill/policy.artifact.example.json` — read the module and write one
  explicit analysis directory.

Put absolute paths in the policy. A scan writes persistent artifacts only
with an explicit `--out <dir>` and a policy that allows that write. Without
`--out`, every command is stdout-only.

## Commands

```text
rille inventory --module <root> [--target T]

rille scan --module <root>
            [--package <path>...] [--file <path>...] [--entry <name>...]
            [--depth N] [--target T]
            [--profile structural|evidence]
            [--findings selected|reachable]
            [--out <dir>]

rille findings --db <dir> [--rule R] [--package P] [--file F]
               [--limit N] [--cursor C] [--max-output-bytes B]

rille inspect --db <dir> --id <candidate> [--view summary|evidence|graph]
              [--max-nodes N] [--max-output-bytes B]

rille validate --db <dir>

rille graph --module <root> --package <path> --entry <name>
            [--depth N] [--format json|mermaid|dot|text|tests] [--target T]

rille audit --module <root> --package <path> --entry <name> [--entry <name>...]
rille parse <dir>...
rille version
rille help
```

### Selector composition

- `--package` and `--file` are repeatable. They contribute the selected
  scopes by union. `--package` is a module-relative package identity
  (`""` is the source-root package); `--file` is a module-root-relative
  source path.
- `--entry` is repeatable and refines the selected scope. `name` matches a
  free function; `Type::name` matches a method. A bare name that only methods
  have lists them in the error.
- No selector means every eligible entry of every selected package.
- An entry that matches two or more declarations is an error with the
  candidates. rille never silently chooses one; add `--package` or `--file`.
- File-level and function-level scans still resolve definitions from other
  files of the package and other packages in the module. The selection only
  changes what is reported and which entries are requested.
- `--findings selected` reports only findings whose occurrences are in the
  selected source scope; `--findings reachable` reports findings from every
  entry the selected entries reach. Resolution is identical in both modes.

Examples:

```sh
# repository
rille scan --module . --out analysis/

# package
rille scan --module . --package interval --profile evidence

# file, still resolving the rest of the package
rille scan --module . --file src/interval/mul.mbt --entry mul_interval_impl

# function
rille scan --module . --package interval --entry Binary::div_ctx --depth 1
```

### Profiles

- `--profile structural` preserves the v0.0.3 analysis capability and runs
  the five structural rules. It computes no semantic facts.
- `--profile evidence` runs the same rules over the same inventory and
  accounting, then computes local semantic facts only for the functions named
  by candidates. Prefer this when you will inspect candidates.

### Bounded queries

`findings` defaults to `--limit 20` (maximum 1000). The response always says
`total`, `returned`, `offset`, `limit`, `truncated`, and `next_cursor` when
more records remain. Pass `next_cursor` back as `--cursor`. A cursor is valid
only for the dataset snapshot and filters that produced it; using it against
another snapshot or filter set is an error.

`inspect --view graph` returns a local excerpt rooted at the candidate's
occurrence, bounded by `--max-nodes` (default 80). `--max-output-bytes` drops
records and sets `truncated` and `omitted_for_bytes`; it never emits invalid
JSON. A single record that cannot fit returns an explicit error document.

## Reading evidence

A candidate carries a `correctness` judgment and separate evidence records.
Each record names:

- the `proposition` (`same_condition_text`, `same_lexical_bindings`,
  `same_reaching_definition`, `value_stability`, `region_compatibility`,
  `same_runtime_value`, `predicate_equivalence`, `same_effect_categories`,
  `behavior_equivalence`, ...);
- the `judgment`: `proven`, `refuted` or `unknown`, never a number;
- the `model` and `assumptions` under which it was made;
- the `verification_method`;
- whether it is a `necessary` obligation of a rewrite.

Rules of interpretation:

- `proven` means proven **under the recorded model and assumptions**, within
  the supported finite domain. It is not a claim about the whole program.
- `refuted` names a counterexample or a reason. A refuted necessary
  obligation blocks the rewrite proposal.
- `unknown` says what was not established. The candidate stays a hypothesis.
- Equal effect categories do not imply equal behavior. Equal shapes do not
  imply equivalent branches or loops.
- An empty or incomplete obligation set is never a proof.
- `UNKNOWN` candidates are preserved and ranked by evidence completeness and
  deterministic order, not by a fake confidence score.

`structural/repeated_condition_text` is the priority rule. Its evidence
separates text equality, lexical binding correspondence, reaching-definition
correspondence, value stability, execution-region compatibility and predicate
equivalence. A changed mutable value between the two occurrences refutes the
rewrite; the RACB-002 anti-rewrite examples are expected to stay refuted or
unknown.

## What not to do

The skill explicitly discourages:

- reimplementing inventory or batch scheduling in a helper script;
- reading all complete graphs by default;
- investigating the same duplicate occurrence repeatedly;
- treating structural candidates as verified defects;
- manually inventing statistics that the `statistics` document already
  derives;
- consuming unbounded output (`--limit`, `--max-nodes`,
  `--max-output-bytes` exist for this);
- claiming a successful rewrite without independent evidence.

Do not write a script to count files, candidates or findings. The inventory
and statistics documents already contain derived counters and an
`accounting_violations` array.

## Exit status

| Status | Meaning |
| --- | --- |
| 0 | success (also help and version) |
| 1 | a defect of rille itself |
| 2 | usage error: bad option, ambiguous or unknown selector, stale cursor |
| 3 | a required file or directory cannot be read (missing or denied) |
| 4 | broken `moon.mod`/`moon.pkg`, parser reports, invalid dataset |
| 5 | an entry cannot be drawn, or a candidate id is not found |

A package other than the entry's that cannot be read does not fail the run:
calls into it stay `unresolved` (`outside_module`). The inventory records the
loss; it is never silent.
