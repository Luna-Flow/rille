# Command reference

Two executables exist, and they are not interchangeable:

| Executable | How to run it | What it has |
| --- | --- | --- |
| published `Luna-Flow/rille/cmd/rille@0.0.4` | `moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 <command>` | the commands under "Commands (published 0.0.4)" only |
| pinned local v0.0.5 build of this branch (unreleased) | see "Running the pinned build" | every command below, including `coverage`, `obligations` and `ledger` |

The procedures (P01–P70) need the local v0.0.5 build. Do not run them with
`@0.0.4` and do not fall back to it silently: its help lists no `obligations`,
`coverage` or `ledger`, and it refuses `inventory --format`, `scan --format`,
`scan --declaration-id`, `findings --format`, `--with-evidence`, `--group-by`
and a repeated `inspect --id`.

## Running the pinned build

Build from a recorded revision of this repository:

```bash
moon build --target native --release   # _build/native/release/build/cmd/rille/rille.exe
moon build --target wasm --release     # _build/wasm/release/build/cmd/rille/rille.wasm
```

`rille version` on this build prints `rille 0.0.4 (commit unknown: ...)`: the
module version is not bumped before release, and a build from a checkout
embeds no commit. Record the repository revision yourself, and identify the
build by its `rille help`, which lists `obligations`, `coverage` and `ledger`.

Every procedure command goes through one shell function, `rille_run`,
defined in [`scripts/rille-run.sh`](../scripts/rille-run.sh). P00 chooses the
mode once:

```bash
. /abs/skill/scripts/rille-run.sh

# wasm under a policy (moonrun is the runtime `moonx --experimental-policy` uses)
RILLE_MODE=wasm
RILLE_WASM=/abs/rille/_build/wasm/release/build/cmd/rille/rille.wasm
RILLE_POLICY_DIR=/abs/policies    # readonly.json query.json artifact.json ledger.json ledger-module.json

# or native, where the task authorizes running with the user's permissions
RILLE_MODE=native
RILLE_EXE=/abs/rille/_build/native/release/build/cmd/rille/rille.exe
```

Then every command names the class of authority it needs, followed by the
rille arguments:

```bash
rille_run readonly inventory --module "$ROOT" --target "$T" --format summary
rille_run artifact scan --module "$ROOT" --target "$T" --out "$DB" --format summary
rille_run query findings --db "$DB" --format compact --limit 10 --max-output-bytes 12000
rille_run ledger ledger annotate --db "$DB" --ledger "$L" --id "$C" --state examined --note '...'
rille_run ledger-module ledger validate --db "$DB" --ledger "$L" --module "$ROOT"
```

`ledger` appears twice in a ledger command: the first is the class, the second
the rille command. In wasm mode the class selects
`$RILLE_POLICY_DIR/<class>.json` and the command runs as `moonrun --policy
<that file> "$RILLE_WASM" <arguments>`. Every argument reaches rille as one
word: no splitting, globbing or `eval`, so paths with spaces or non-ASCII
characters and notes with shell metacharacters arrive unchanged. The runner's
own refusals (no mode, an unknown class, a relative path, a missing policy
file) print one line on stderr and return 125 without starting rille; any
other status is rille's (`troubleshooting.md`).
[`scripts/rille-run.test.sh`](../scripts/rille-run.test.sh) checks all of this
in bash and zsh against both builds.

The native build reads and writes with the invoking user's permissions and
enforces no policy: in native mode the class is checked but not enforced. Use
it only where the task authorizes that, and say so in the record. It also follows a package directory that is a symlink out of the
module, which the wasm build under a policy does not (the v0.0.5 gate logs,
steps 74): containment is the policy's, not rille's. `$POLICY` and every path
inside a policy are absolute.

What has been run with these policies: the pinned wasm build under `moonrun
--policy` (the gate and `evaluation/release-0.0.5/v0.0.5/logs/skill/`).
What has not: `moonx --experimental-policy` with the v0.0.5 commands, because
v0.0.5 is not published. `moonrun` resolves every path a policy names when it
starts, so create the analysis and ledger directories (empty) before the first
command; `scan --out` and `ledger init` accept an empty directory.

## Policies

Five example policies ship with the skill, one per `rille_run` class. Copy
each to `<class>.json` in the policy directory and replace the absolute paths
before use. Each turns off every capability it does not name: no network,
environment or process access.

| Class | Policy | Reads | Writes | For |
| --- | --- | --- | --- | --- |
| `readonly` | `policy.readonly.example.json` | the module | — | `inventory`, stdout `scan`, `graph`, `audit`, `parse` |
| `artifact` | `policy.artifact.example.json` | the module and the analysis directory | the analysis directory | `scan --out <dir>` |
| `query` | `policy.query.example.json` | the analysis directory | — | `findings`, `inspect`, `validate`, `obligations`, `coverage` |
| `ledger` | `policy.ledger.example.json` | the analysis directory, the ledger and the named input files | the ledger | every `ledger` command except `ledger validate --module` |
| `ledger-module` | `policy.ledger-module.example.json` | the module, the analysis directory and the ledger | the ledger | `ledger validate --module` |

A policy that denies a needed read or write fails with exit 3 and writes
nothing. Use the policy for the operation; do not widen one beyond the
authorized scope.

## Requirements the parser enforces (v0.0.5)

Each of these is a usage error (exit 2) with the message shown:

| Invocation | Message |
| --- | --- |
| `inventory --package P` without `--format summary` | `inventory: --package needs --format summary; the full inventory has no scoped schema` |
| `scan --format summary` without `--out` | `scan: --format summary needs --out` |
| `findings --with-evidence` without `--format compact` | `findings: --with-evidence needs --format compact` |
| `findings --group-by rule --limit N` (also `--cursor`, `--with-evidence`) | `findings: --group-by takes no --limit` |
| a page that cannot fit `--max-output-bytes` | e.g. `no compact findings page fits max_output_bytes=300` |

## Commands (published 0.0.4)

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
            [--width N | --no-truncate] [--fold] [--hide NAMES]

rille audit --module <root> --package <path> --entry <name> [--entry <name>...]
rille parse <dir>...
rille version
rille help
```

## v0.0.5 working-tree commands

These exist in the v0.0.5 working tree and are not in the published `@0.0.4`.
Until v0.0.5 is released, run them with the pinned build above and record the
source revision in any report.

```text
rille inventory --module <root> [--target T]
                [--format full|summary] [--package <path>...]

rille scan --module <root> [--package <path>...] [--file <path>...]
           [--entry <name>...] [--declaration-id ID...]
           [--depth N] [--target T]
           [--profile structural|evidence] [--findings selected|reachable]
           [--out <dir>] [--format full|summary]

rille findings --db <dir> [--rule R] [--package P] [--file F]
               [--limit N] [--cursor C] [--max-output-bytes B]
               [--format full|compact] [--with-evidence] [--group-by rule]

rille inspect --db <dir> --id <candidate> [--id <candidate>...]
              [--view summary|evidence|graph]
              [--max-nodes N] [--max-output-bytes B]

rille obligations --db <dir> --id <candidate> --kind <kind> [--site S]
                  [--max-output-bytes B]

rille coverage --db <dir> [--status complete|partial|failed|not_run]
               [--group-by package|reason|declaration-kind|status]
               [--limit N] [--cursor C] [--max-output-bytes B]

rille ledger init --db <dir> --out <ledger>
rille ledger annotate --db <dir> --ledger <dir> --id <id> --state <state> [--note T]
rille ledger claim --db <dir> --ledger <dir> --input <file>
rille ledger record --db <dir> --ledger <dir> --input <file>
rille ledger decide --db <dir> --ledger <dir> --input <file>
rille ledger query --db <dir> --ledger <dir>
                   [--state S] [--kind K] [--id I]
                   [--limit N] [--cursor C] [--max-output-bytes B]
rille ledger validate --db <dir> --ledger <dir> [--module <root>]
```

What they add, in one line each:

| Command | Prints | Reads |
| --- | --- | --- |
| `inventory --format summary` | `rille.inventory-summary/1` counts for the selected packages | the module |
| `scan --format summary` | `rille.scan-summary/1`, after writing the dataset | the module, and writes `--out` |
| `findings --format compact` | `rille.findings/2`: one exact first site per candidate, counts, unique packages/files, `next_action` | dataset metadata only |
| `findings --with-evidence` | the same plus a bounded evidence summary per listed candidate: raw and effective judgment counts, current, historical, structural, undecided and rejected counts, and at most three excerpts with their admission | the listed candidates' evidence files, through the same validated reader as `validate` and `obligations` |
| `findings --group-by rule` | `rille.finding-groups/1` | dataset metadata only |
| `inspect --id A --id B` | `rille.inspect-batch/1` in request order | the union of the planned artifacts, once each |
| `obligations` | `rille.obligations/1`: the rewrite plan of one candidate for one named rewrite | the candidate's own evidence file |
| `coverage` | `rille.coverage/1`: a bounded summary of the accounting and `complete_claim`, plus a page of entry traces with selectors; with `--group-by`, `rille.coverage-groups/1`: a page of per-package, per-reason, per-kind or per-status counts | dataset metadata and entry records only |
| `ledger ...` | `rille.ledger-*` documents | the dataset (read-only) and the ledger |

`ledger query` selection: `--state` compares a candidate's investigation
state and excludes source-only claims (they have no candidate state);
`--kind` keeps candidate rows with at least one link of that kind and shows
only those claims, and matches a source-only claim on its own kind; `--id` is
exact (a candidate id, a linked claim id projected to that claim, or a
source-only claim id) and an id that names both a candidate and a claim is
refused. Each candidate row carries `latest_claim_decision` with the claim
that made it, never an aggregate judgment; every decision shows
`reviewed_claim_judgment` with `provenance: agent_submitted`.

`--group-by` rejects `--cursor`, `--limit` and evidence. A compact cursor is
`v2` and is never interpreted as the legacy `v1` cursor. A policy for the
ledger must read the dataset, read and write the ledger, and read only the
input files named explicitly: `policy.ledger.example.json`.

`obligations` answers one question: what would a rewrite of this kind have to
prove for this candidate, and what does the dataset already establish? The
obligation table belongs to the kind, not to the dataset. Seven kinds are fixed
names, in this order: `remove_repeated_condition`, `hoist_condition`,
`merge_branches`, `extract_function`, `fuse_loops`, `cache_value` and
`remove_unreachable_branch`; `merge_repeated_condition`,
`merge_similar_branches` and `merge_similar_loops` are deprecated aliases and
the plan reports the canonical kind. A metric rule (decision density) names no
rewrite, and a kind asked for a rule it does not apply to is a usage error that
lists the kinds the rule takes. `--site <site>` names the one exact site a
`remove_unreachable_branch` plan is about; without it that row is `unknown`
with `specific_site_required` and the plan lists the available sites.

A row is judged only by records the validated evidence reader admits for it:
the same candidate, source snapshot, target, corrected semantic model and
assumptions, and a typed subject that covers exactly the sites the row is
about. A matching proposition name is not enough, and a record from an older
dataset without a subject is an observation. `proven` needs an admissible
proof, `refuted` an admissible counterexample (it outranks a proof),
`unknown` means the row applies but nothing admissible establishes it
(including `proposal_scope_missing`, when the row needs a concrete interval or
target the generic plan does not have), and `missing` means no record applies
at all. The plan's `status` is `blocked` (something is refuted), `incomplete`
(nothing refuted, something unknown or missing) or `obligations_met`. None of
them certifies a rewrite: `transformation_correctness` stays `unknown` and
`certifies_transformation` is `false` in every plan. A record the producer
marked `necessary` that the table does not plan is listed under
`necessary_not_planned` and keeps the plan incomplete while it is not proven.
A `--profile structural` dataset holds no records, so the command refuses it
and says to rescan with `--profile evidence`. See
`references/transformations.md` for the rows and the two that analyzer records
can discharge today.

## Ledger storage rules

- `--db` and `--ledger` are both absolute or both relative, with forward
  slashes only. A `.`/`..` component, an empty component, a backslash, a drive
  letter, a NUL byte, or one directory containing the other is refused, for
  every action, before anything is created or read.
- A ledger holds `ledger.json`, `events/NNNNNNNNNNNN.json` (twelve digits) and
  `artifacts/`. Every event file must be named after its own sequence, and an
  unexpected, missing, duplicated or partial event is an error. Nothing is
  repaired automatically.
- Submitted artifacts are UTF-8 text under `artifacts/`, referenced by an
  exact relative path and a lowercase 64-digit SHA-256 over the file bytes.
  Only referenced paths are read; a missing, unreadable or non-UTF-8 file is an
  error, never empty content. A readable zero-byte file is valid when its
  digest is the digest of empty content.
- The chain is a hash chain, not an authenticated log: without an external,
  trusted head it cannot detect deleting a suffix or replacing the whole
  chain. Use a write-once medium or an external head if that matters.
- There is no atomic rename in this filesystem API. A write is a single-writer
  existence check followed by a write; crashes are detected at replay, and
  concurrent writers are not supported. Separate ledgers per agent.
- Symlinks are not resolved, so this tool cannot prove physical isolation;
  the policy (read-only dataset, write-only ledger directory) is what provides
  it. Host-isolation smoke tests are `NOT_RUN` where the platform cannot
  enforce them.


## moonx examples (published 0.0.4)

These use only the 0.0.4 commands and run against the published package.
For the v0.0.5 commands, substitute the pinned build for the `moonx` prefix.

```bash
POLICY=/absolute/path/policy.readonly.example.json
QUERY=/absolute/path/policy.query.example.json
ARTIFACT=/absolute/path/policy.artifact.example.json

# version
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 version

# inventory
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 inventory --module /abs/module

# package scan (evidence profile, stdout only)
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 scan \
  --module /abs/module --package interval --profile evidence

# file scan, still resolving the rest of the package
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 scan \
  --module /abs/module --file src/interval/mul.mbt --entry mul_interval_impl

# persistent evidence dataset (writes under the artifact policy)
moonx --experimental-policy "$ARTIFACT" Luna-Flow/rille/cmd/rille@0.0.4 scan \
  --module /abs/module --package interval --profile evidence \
  --out /abs/analysis/interval

# validate a stored dataset (read-only over the dataset)
moonx --experimental-policy "$QUERY" Luna-Flow/rille/cmd/rille@0.0.4 validate --db /abs/analysis/interval

# findings (bounded)
moonx --experimental-policy "$QUERY" Luna-Flow/rille/cmd/rille@0.0.4 findings \
  --db /abs/analysis/interval --limit 20

# cursor pagination: pass next_cursor back unchanged
moonx --experimental-policy "$QUERY" Luna-Flow/rille/cmd/rille@0.0.4 findings \
  --db /abs/analysis/interval --limit 20 --cursor '<next_cursor>'

# inspect summary (reads no payload artifacts)
moonx --experimental-policy "$QUERY" Luna-Flow/rille/cmd/rille@0.0.4 inspect \
  --db /abs/analysis/interval --id <candidate> --view summary

# inspect evidence (reads only that candidate's evidence file)
moonx --experimental-policy "$QUERY" Luna-Flow/rille/cmd/rille@0.0.4 inspect \
  --db /abs/analysis/interval --id <candidate> --view evidence

# inspect graph (reads only the occurrence entries' graphs)
moonx --experimental-policy "$QUERY" Luna-Flow/rille/cmd/rille@0.0.4 inspect \
  --db /abs/analysis/interval --id <candidate> --view graph --max-nodes 80
```

A dataset may live outside the module root: point the `query` policy at the
analysis directory only.

## Selectors

- `--package` and `--file` are repeatable; they contribute scopes by union.
  `--package` is a module-relative package identity (`""` is the source-root
  package); `--file` is a module-root-relative source path.
- `--entry` is repeatable and refines the selected scope. `name` matches a free
  function; `Type::name` matches a method. A bare name that only methods have
  lists them in the error.
- `--declaration-id` selects one declaration exactly. Prefer the `selector`
  that `inventory` and `coverage` print (`rille.declaration/1:` followed by
  length-prefixed fields): it decodes without delimiter guessing, so paths
  with spaces or colons are exact, and it names the source snapshot and target,
  so a selector from another snapshot or target is refused. The display text
  `<reference> kind=fn|method|impl` (`canonical`) is still accepted when exactly
  one declaration of the module prints it; two that print the same text are an
  ambiguity error listing both. There is no display-name or fuzzy fallback, so
  a wrong `--package` or `--file` cannot widen the scan; a malformed id is a
  usage error, an id outside the selected scope is an unknown entry, and an
  extern stub is excluded.
- No selector means every eligible entry of every selected package.
- An entry that matches two or more declarations is an error with the
  candidates. rille never picks one silently; add `--package` or `--file`.
- File- and function-level scans still resolve definitions from other files and
  packages. Selection changes what is reported and which entries are requested,
  never what is resolved.
- `--findings selected` reports only findings whose occurrences are inside the
  selected source scope; `--findings reachable` also reports findings from
  entries the selected entries reach. Resolution is identical in both modes.

## Profiles

- `--profile structural` runs the five structural rules and computes no
  semantic facts.
- `--profile evidence` runs the same rules, then computes local semantic facts
  for the functions named by candidates. Prefer it when you will inspect
  evidence.

## Bounded queries

- `findings` defaults to `--limit 20` (maximum 1000). The response always
  reports `total`, `returned`, `offset`, `limit`, `truncated` and, when more
  records remain, `next_cursor`. Pass `next_cursor` back as `--cursor` unchanged.
- A cursor is bound to the dataset id, filters and offset; using it against
  another dataset or filter set is an error.
- `findings` builds the largest page that fits `--max-output-bytes`; if a single
  candidate cannot fit, it exits nonzero instead of emitting an empty success.
- `inspect --view graph` returns a local excerpt rooted at the candidate's
  occurrence, bounded by `--max-nodes` (default 80). `summary` reads no payload
  artifacts; `evidence` reads only the candidate's own evidence file; `graph`
  reads only the graphs of its occurrence entries.
- If an `inspect` response cannot fit `--max-output-bytes`, rille exits nonzero.
  Reduce `--max-nodes` or raise `--max-output-bytes`. rille never silently
  truncates a response.
- `validate` checks every stored artifact, identity, cross-reference and
  statistic and exits nonzero on any inconsistency. `findings` checks metadata
  only; `inspect` checks the artifacts it reads.

## Output documents

- `rille.inventory/1` — `inventory`; `rille.inventory-summary/1` —
  `inventory --format summary` (v0.0.5).
- `rille.scan/1` — `scan`; `rille.scan-summary/1` — `scan --out <dir>
  --format summary` (v0.0.5).
- `rille.findings/1` — `findings`; `rille.findings/2` — `findings --format
  compact`; `rille.finding-groups/1` — `findings --group-by rule` (v0.0.5).
- `rille.inspect/1` — `inspect`; `rille.inspect-batch/1` — `inspect` with a
  repeated `--id` (v0.0.5).
- `rille.coverage/1` and `rille.coverage-groups/1` — `coverage` (v0.0.5).
- `rille.ledger-init/1`, `rille.ledger-event/1`, `rille.ledger-query/1`,
  `rille.ledger-validate/1` — `ledger` (v0.0.5).
- `rille.obligations/1` — `obligations` (v0.0.5): `candidate`, `rewrite` (kind, intent,
  rules), `obligations` (one row per obligation with `proposition`, `requires`,
  `status`, and the records that state it), `models` (each distinct model id
  once, referenced by index from a row), `counts`, `status`,
  `necessary_not_planned`, `transformation_correctness` and
  `certifies_transformation`.
- `rille.validate/1` — `validate`.
- `rille.graph/1` — `graph --format json`.
- `rille.audit/1` — `audit`.

Every output names its producer. The `graph` `json` format never cuts texts;
the human formats cut at `--width` (default 80) or `--no-truncate`.
