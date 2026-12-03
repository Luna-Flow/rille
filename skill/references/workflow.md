# Agent workflows

Each workflow is bounded, read-only where it says so, and ends with independent
verification. `$R` is the `moonx --experimental-policy "$POLICY"
Luna-Flow/rille/cmd/rille@0.0.4` prefix from `commands.md`.

## A. Single-function review

Goal: review one declaration's branches.

1. **Locate the declaration.** `inventory --module <root>` and find the
   `file:line:col` of the function.
2. **Draw its graph.** `graph --module <root> --package <p> --entry <name>
   --depth 1`. The graph is a map of the decisions, not the program.
3. **Read the source** at the reported sites.
4. **Run a function-scoped evidence scan.** `scan --module <root> --package <p>
   --entry <name> --profile evidence`.
5. **Establish atomic claims** for each candidate: which proposition, which
   judgment, under which model and assumptions.
6. **Independently validate** each claim against the source or a test. Do not
   report rille's `proven` as your own without that check.

## B. Package audit

Goal: audit one package end to end.

1. `inventory --module <root>` once.
2. `scan --module <root> --package <p> --profile evidence --out <dir>` under the
   artifact policy.
3. `validate --db <dir>` under the query policy; exit 0 means internally
   consistent.
4. `findings --db <dir> --limit 20`; page with `next_cursor`.
5. `inspect --db <dir> --id <id> --view evidence` for the candidates worth
   reading, then `--view graph`.
6. Verify each observation against the source.

## C. File audit

Goal: audit one file while keeping cross-file resolution.

1. `inventory --module <root>`; note the file's package.
2. `scan --module <root> --file <path> --profile evidence --out <dir>` under the
   artifact policy (optionally `--entry <name>`). The scan still resolves
   callees from the rest of the package and module.
3. `validate --db <dir>`, then page findings and inspect as in B.

## D. Repository audit

Goal: audit a deliberately chosen scope with coverage accounting.

1. `inventory --module <root>` once; check that `accounting_violations` is
   empty. `accounting` holds the derived counters; it is not expected to be
   empty.
2. Choose a scope explicitly — a package, a set of files, or a set of entries —
   rather than every entry.
3. `scan --module <root> <selectors> --profile evidence --out <dir>`.
4. `validate --db <dir>`.
5. Prioritize candidates, page with `findings`, and inspect only the top ones.
6. Track coverage: do not claim complete coverage when any requested entry was
   `partial`, `failed` or `not_run`.

## E. Refactoring

Goal: change code only after independent evidence.

1. **Collect evidence first** (workflow A or B). Record the candidate id, the
   propositions, their judgments and the model/assumptions.
2. **Formulate the transformation** explicitly and verify it against the
   evidence: every necessary obligation must be `proven`, and a changed
   reaching definition alone does not establish a changed runtime value.
3. **Edit the source.**
4. **Run the regression tests.**
5. **Rescan the affected scope** and compare: the source snapshot changed, so
   **candidate ids are not stable across snapshots**; compare by rule, summary
   and sites, not by id.
