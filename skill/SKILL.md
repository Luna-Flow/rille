---
name: rille
description: Analyze MoonBit repositories with decision graphs, scoped static analysis, bounded candidate queries and local semantic evidence. Use for code review, repository audits, branch simplification, duplicate conditions, refactoring and regression investigation.
---

# rille

`rille` analyzes MoonBit modules. It answers three separate questions and never
conflates them:

1. **What exists?** A target-aware inventory of packages, files, declarations,
   exclusions and diagnostics.
2. **What is structurally suspicious?** Five structural rules run over a chosen
   scope (repository, package, file or function), producing *candidates*.
3. **What can be established locally?** Parser-free semantic facts — bindings,
   reaching definitions, regions, effects and finite Boolean judgments —
   attached to a candidate as *atomic evidence*.

## Four things you must keep apart

| Term | Meaning | Can it prove a rewrite? |
| --- | --- | --- |
| **structural candidate** | A rule matched: repeated condition text, deep nesting, decision density, similar branch/loop shape. | No. It is a hypothesis to read. |
| **atomic evidence** | One proposition with a `proven` / `refuted` / `unknown` judgment, under a recorded model and assumptions. | No, by itself. |
| `obligation_status` | The judgment over the full set of rewrite obligations. `unknown` unless every necessary obligation is `proven`. | No. It proves the obligations, not the transformation. |
| `transformation_correctness` | The judgment of a *named* transformation. This release never attaches one, so it stays `unknown`. | Only for a named transformation that was independently verified. |

Rules that always hold:

- **No structural finding or proven atomic proposition alone establishes
  rewrite correctness.**
- **A proven obligation set does not establish transformation correctness.**
  Correctness requires independently verifying a concrete, named
  transformation.
- **A changed reaching definition does not necessarily establish a changed
  runtime value** — that observation is `unknown` for the value.
- `unknown` is never promoted to `proven`. Do not treat missing evidence as
  evidence.

## Run

The published executable runs through `moonx` with an absolute-path policy:

```bash
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 \
  <command> [args...]
```

Three policies ship with this skill (replace the absolute paths):

- `policy.readonly.example.json` — read the module only; no writes. For
  `inventory`, stdout-only `scan`, `graph`, `audit`, `parse`.
- `policy.query.example.json` — read one analysis directory only; no writes.
  For `findings`, `inspect` and `validate`, which read the dataset directory,
  not the module.
- `policy.artifact.example.json` — read the module and write one analysis
  directory. For `scan --out <dir>`.

A scan writes persistent artifacts only with an explicit `--out <dir>` and a
policy that allows that write. Everything else is stdout-only.

## Workflow

```text
inventory -> scoped scan -> bounded findings -> inspect evidence
          -> inspect graph and source -> independent validation -> edit
          -> rescan affected scopes
```

1. **Inventory** the module once per target; read the accounting.
2. **Scan a scope** (package/file/function), not the whole repository by
   default.
3. **Page candidates** with `--limit` and `--max-output-bytes`; follow
   `next_cursor`, never raise the limit to "see everything".
4. **Inspect evidence** for one candidate id; read each proposition, its
   judgment, model, assumptions and method.
5. **Inspect the local graph** (`--view graph --max-nodes N`), then the source
   at the reported `file:line`.
6. **Formulate atomic claims** yourself and validate each against the source or
   a test. rille's evidence is local and finite.
7. **Edit only after** every necessary obligation is `proven`, and **rescan**
   the affected scope; compare candidate ids and evidence.

Candidate ids are source-snapshot-bound. Do not assume an id from one snapshot
identifies the same candidate after the source changes.

## Commands

```text
rille inventory --module <root> [--target T]

rille scan --module <root>
            [--package <path>...] [--file <path>...] [--entry <name>...]
            [--depth N] [--target T]
            [--profile structural|evidence] [--findings selected|reachable]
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

Full option semantics and examples: `references/commands.md`.

## Exit status and recovery

| Status | Meaning | Recovery |
| --- | --- | --- |
| 0 | success | — |
| 1 | internal defect | report the command and output verbatim |
| 2 | usage error, ambiguous/unknown selector, stale cursor | re-read the entry name or selector; use the returned cursor unchanged |
| 3 | a required file/dir cannot be read (missing or policy-denied) | add the path to the policy's `fs.read`, or fix the path |
| 4 | broken `moon.mod`/`moon.pkg`, parser reports, or invalid dataset | fix the source, or run `rille validate --db <dir>` for the first error |
| 5 | entry cannot be drawn, or candidate id not found | add `--package`/`--file`, or re-read the candidate id from `findings` |

**Byte-budget errors** (`budget too small`): reduce `--max-nodes` for a graph
view, or raise `--max-output-bytes` within the task's own limits. rille never
silently truncates a response.

Common failure modes and recovery: `references/troubleshooting.md`.

## Efficiency rules

Do **not**:

- dump all graphs into the context; inspect one candidate's local graph at a
  time;
- rebuild rille's inventory, deduplication or counting in helper scripts;
- re-investigate the same occurrence repeatedly; cache by candidate id and
  site;
- consume unbounded query output; use `--limit`, `--cursor` and
  `--max-output-bytes`;
- treat `unknown` evidence as `proven`;
- claim complete coverage when an entry was `partial`, `failed` or `not_run`.

## Where to read more

- Agent workflows (review / audit / file / repository / refactor):
  `references/workflow.md`
- Evidence propositions and interpretation: `references/evidence.md`
- Every flag, selector and output field: `references/commands.md`
- Recovery by exit status and failure mode: `references/troubleshooting.md`
