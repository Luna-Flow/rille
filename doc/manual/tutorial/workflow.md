# The agent workflow

This tutorial follows one review from inventory to a verified rewrite.

## 1. Inventory

```sh
rille inventory --module /path/to/module --target native
```

Read `accounting` and `accounting_violations`. `discovered` must equal
`selected + excluded`; `requested` must equal `complete + partial + failed +
not_run`. A failed package is not omitted: it has a `package_config_missing`
exclusion and a diagnostic. Test files and target-excluded files are explicit
exclusions.

## 2. Scoped scan

```sh
rille scan --module /path/to/module --package interval \
  --profile evidence --out analysis/interval
```

Package and file selectors choose the reported scope; entry selectors refine
it. A file scan still resolves from other files of the package and from other
packages. Use `--findings selected` when you only care about the selected
source; `--findings reachable` includes findings from expanded callees.

## 3. Bounded query

```sh
rille findings --db analysis/interval --rule structural/repeated_condition_text \
  --limit 10 --max-output-bytes 20000
```

The response reports total/returned/offset/truncated and a `next_cursor`.
Continue with `--cursor`; do not remove the limit to "see everything".

## 4. Inspect evidence

```sh
rille inspect --db analysis/interval --id cand-... --view evidence
```

Read each proposition. `proven` means proven under the recorded model and
assumptions; `refuted` blocks the corresponding rewrite; `unknown` says what
was not established. A candidate with no necessary obligations is never a
proof.

A changed mutable value between two occurrences refutes
`same_reaching_definition` and leaves `value_stability` and `same_runtime_value`
`unknown`: a different definition is not a concrete runtime value difference.
The rewrite stays blocked because a necessary obligation is not proven, and no
record claims a difference the tool did not compute.

## 5. Inspect the local graph and source

```sh
rille inspect --db analysis/interval --id cand-... --view graph --max-nodes 60
```

Then open the reported `file:line`. The graph is a map of the decisions the
flow meets; the source is the program.

## 6. Formulate atomic claims

Write each claim separately:

- the normalized condition text is identical;
- the referenced lexical bindings are the same;
- the reaching definitions are the same;
- the values are stable;
- the execution-region kinds are compatible;
- the predicates are equivalent in the finite Boolean model.

Do not merge them into "this condition is repeated, so hoisting is safe".

## 7. Validate independently

For a finite Boolean claim, check the model and assumptions and, where it
matters, test the function. For a changed value, test both entry paths. rille
does not replace this check.

## 8. Rewrite and rescan

Rewrite only after every necessary obligation is proven. Rescan the affected
file or package and compare candidate ids and evidence. A successful build is
not a proof of behavioral equivalence.

## Anti-patterns

- Reimplementing inventory or scheduling in a helper script.
- Reading every complete graph by default.
- Investigating duplicate occurrences repeatedly.
- Treating a structural candidate as a verified defect.
- Inventing statistics: `statistics.json` and `accounting` are derived.
- Unbounded output; use the bounds.
- Claiming a rewrite succeeded without independent evidence.
