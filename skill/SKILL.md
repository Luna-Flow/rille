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
- `policy.ledger.example.json` — read the dataset, read and write the ledger,
  and read only the input files named explicitly. For every `rille ledger`
  command.

A scan writes persistent artifacts only with an explicit `--out <dir>` and a
policy that allows that write. `rille ledger` writes only inside its own
`--ledger` directory. Every other command is stdout-only. The `v0.0.5`
commands below are working-tree commands, not published ones; pin the version
in any report until v0.0.5 is released.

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

## Investigation protocol (v0.0.5 working tree)

The commands in this section exist in the v0.0.5 working tree, not in the
published `@0.0.4`. Read `references/commands.md` for what each one prints.
They reduce mechanical queries; they do not prove anything by themselves.

1. **Orient with summaries.** `inventory --format summary` counts a package
   scope in a few hundred bytes; `scan --format summary --out <db>` persists
   the dataset and prints its identity and counts instead of the manifest.
2. **List candidates, do not inspect them.** `findings --format compact`
   gives each candidate one exact first site (file, span, entry, node),
   distinct site and occurrence counts, unique packages and files, the
   evidence count and a `next_action`. That is enough to choose what to read.
3. **Group before paging.** `findings --group-by rule` shows the size of each
   rule family. Investigate across rules; do not spend the budget on one
   family because it is first, and never dismiss a whole group from its size
   or rule name: each candidate is judged on its own sites.
4. **Fetch evidence only for chosen candidates.** `--with-evidence` adds a
   bounded summary with at most three exact propositions. It counts the raw
   judgments as stored and the effective ones apart: a Boolean record of a
   withdrawn semantic model is a `historical_observation` whose effective
   judgment is `unknown`, and a structural observation is never a semantic
   proof. `inspect --id A --id B` reads several candidates in one request.
5. **Choose the cheapest adequate oracle.** A direct source read or a written
   contract can come before any evidence query; `unknown` means unresolved and
   is never a reason to reject a candidate. Fetch analyzer evidence when it is
   cheaper than reading the source, and read the graph excerpt only when the
   local flow matters.
6. **Plan the obligations of a named rewrite.** `obligations --db <dir> --id
   <candidate> --kind <kind> [--site <site>]` lists every row of that kind's
   fixed table and what the dataset established for each: `proven`,
   `refuted`, `unknown` (asked but not established) or `missing` (never
   asked). A refuted row makes the plan `blocked`; any unknown or missing row
   leaves it `incomplete`. A site-scoped row such as `path_unsatisfiable` is
   answered only for the exact site named with `--site`. No plan certifies a
   rewrite: `obligations_met` is still not a proof, and the concrete patch
   needs its own independent verification.
7. **Record what you did.** `rille ledger` keeps investigation state, claims,
   evidence submissions and decisions next to the dataset, so a restarted
   process resumes instead of re-reading. The ledger never changes the
   dataset; it is the only command group here that writes beyond `--out`.

For a package audit, compact queries come first. For one obvious function, a
plain source read is often cheaper than any scan, and the tool is not
mandatory.

`unknown` stays `unknown`: no summary, grouping or `next_action` promotes it,
and the ledger's `proven` records a reviewed claim under its own assumptions,
never a machine proof.

Triage table, safeguards and what never to infer: `references/triage.md`.

## Claims and independent verification

Separate five things in every report:

| Thing | Where it comes from | What it supports |
| --- | --- | --- |
| structural candidate | a rule matched | a hypothesis to read |
| analyzer atomic evidence | `inspect --view evidence` | one proposition, under a model |
| submitted claim | your own reading | a falsifiable statement |
| decision | the reviewer | what to do about it |
| transformation correctness | a named, independently verified patch | the rewrite |

The oracle ladder, from cheapest to most expensive: documented contract, then
existing tests, then a source trace or bounded proof, then a compile probe or
differential test against a reference, then a paired benchmark when the claim
is about measured benefit. Choose the cheapest method that is adequate for the
claim. Details and the negative examples: `references/verification.md` and
`references/claims.md`.

## Budget, coverage and stopping

- Phase budget: 10% orient, 15% triage, 50% investigation, 25% verification
  and reporting. The percentages guide attention; they are not a wall clock.
- Stop when the budget is enforced externally, when the defined queue is
  exhausted, or on a genuine blocker. "I ran out of candidates to inspect" is
  saturation only if the queue really is empty or every remaining candidate is
  deferred with a recorded limitation.
- Report investigated, deferred and unexamined distinct sites and candidates,
  the remaining queue, unvisited files and why, and the failed/partial entry
  counts. Saturation is about the candidate queue, not about files read: a
  deferred candidate is not proven harmless, and a file read is not behavior
  coverage. `rille coverage` reports the entry accounting and its
  `complete_claim`. See `references/coverage.md`.

## Commands

Published in `@0.0.4`:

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

Only in the v0.0.5 working tree (unreleased): the summary and compact
formats, `scan --declaration-id <selector>`, and

```text
rille obligations --db <dir> --id <candidate> --kind <kind> [--site <site>]
                  [--max-output-bytes B]
rille coverage --db <dir> [--status S] [--group-by D] [--limit N]
               [--cursor C] [--max-output-bytes B]
rille ledger init|annotate|claim|record|decide|query|validate ...
```

`rille ledger validate --module <root>` additionally checks every cited source
location against the source text, after verifying each file against the
dataset's stored digest; without it only paths and coordinate shape are
checked, and the report says so.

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

- Triage table, sampling and safeguards: `references/triage.md`
- Oracles, fixtures and benchmark discipline: `references/verification.md`
- Claims, evidence and decisions in the ledger: `references/claims.md`
- Obligations to name before a rewrite: `references/transformations.md`
- Accounting, failures and saturation: `references/coverage.md`
- A tested ledger session: `examples/ledger-session.md`
- Agent workflows (review / audit / file / repository / refactor):
  `references/workflow.md`
- Evidence propositions and interpretation: `references/evidence.md`
- Every flag, selector and output field: `references/commands.md`
- Recovery by exit status and failure mode: `references/troubleshooting.md`
