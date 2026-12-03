# Documentation fact checker

The documentation states facts that the code decides: which commands and
flags exist, which rewrite kinds a rule admits, which policy a runner class
uses, which exit statuses the CLI returns. [`facts.json`](facts.json)
registers each of them, and [`check.mbtx`](check.mbtx) checks every one
against its authority. From the repository root:

```bash
moon run scripts/doccheck/check.mbtx                 # check every fact
moon run scripts/doccheck/check.mbtx -- --mutations scripts/doccheck/mutations.json
moon run scripts/doccheck/check.mbtx -- --help-file <file>   # help text from a file
```

Without `--help-file` the help text comes from `moon run src/cmd/rille --
help`, so the check uses the CLI of the checkout. The checker prints one
`PASS` or `FAIL` line per fact, each failure with its file and line, and
exits 1 if a fact fails. CI runs both commands (`.github/workflows/ci.yml`),
the skill publish job runs the first, and so does `just ready`.

## The register

Each entry of `facts.json` has these fields:

| Field | Content |
| --- | --- |
| `fact_id` | a stable name, unique in the register |
| `documentation_location` | the files the fact is about; a path ending in `/` covers every `.md` file below it, and `<help>` is the `rille help` text |
| `code_authority` | the files whose content decides the fact |
| `expected_fact` | the fact, in one sentence |
| `verification_method` | how the checker verifies it (below) |
| `params` | the method's arguments, if any |

A field missing, or a `verification_method` the checker does not know, fails
the run: a fact is never skipped.

| Method | What it compares |
| --- | --- |
| `cli_commands` | every documented invocation (a fenced command line, joined over `\` and synopsis continuations, or an inline code span) names a command and flags in the help's usage block |
| `cli_arguments` | every flag that takes a value has one; an inline span may end at the flag |
| `cli_classes` | every `rille_run <class>` uses a class the runner accepts and the class the command needs |
| `cli_kinds` | every literal `obligations --kind` is a canonical kind, not an alias |
| `cli_rules` | every literal `--rule` is a rule id of `src/audit/structural` |
| `ordered_list` | a list in prose (between two markers) equals the kinds, or the aliases, of `src/obligation` in order |
| `kind_table` | the kind table's rules and plan rows equal `RewriteKind::rules` and `RewriteKind::obligations` |
| `rule_table` | the triage table's rules and admitted kinds equal the code's |
| `links` | every relative markdown link resolves to a repository path |
| `procedures` | every procedure the skill index names has a file, a link to the gates and a worked trace |
| `version_labels` | published, released, documented and printed versions equal `moon.mod`; an unreleased one does not |
| `policy_table` | the policy table's classes, policy files and commands match the runner and the example policies |
| `trace_transitions` | every worked trace row is a transition of the gate table |
| `api_interfaces` | every line of an `mbti` block on an API page is a declaration of the package's `pkg.generated.mbti` |
| `cli_synopsis` | the CLI page's usage block is the help's usage block, word for word |
| `exit_table` | the exit-status table lists the statuses the CLI and the runner return |
| `bundle_catalog` | the skill publish job lists every file the skill index links and every example policy |

## Exceptions

A fact may list `params.exceptions`, each with `file`, `contains` (text of the
failure message) and `reason`. A failure in that file whose message contains
that text is excused. An exception that excuses nothing fails the fact, so an
exception cannot outlive what it was written for. There is one:
P40 names `rille obligations --kind abstraction_design` only to forbid
inventing it.

## Mutations

[`mutations.json`](mutations.json) holds documentation and code faults, one
per entry: replace `find` (which must occur exactly once) with `replace` in
`file`, or `remove` a path. A run with `--mutations` first requires every
fact to hold, then applies each fault to an in-memory copy and requires the
fact named by `expect` to fail. A fault that no fact catches, or whose text no
longer occurs exactly once, fails the run. The faults cover each detector:
unknown flags, commands and classes, a missing argument, bad and deprecated
kinds, a rule without its prefix, kind/rule pairs changed in the
documentation and in the code, broken links and removed files, missing
procedure files and traces, contradictory version labels, policy, kind,
triage, trace, exit-status and bundle tables gone stale from either side,
interface drift, and an unused exception.

## Adding a fact

Add an entry to `facts.json` with an existing method, or add a method to
`check.mbtx` and a mutation that only that method catches. Run both commands
before committing.

## Limits

The checker reads the documentation as text: an invocation is recognized by
its leading `rille`, `rille_run` or `moon run src/cmd/rille --`, or by an
inline span that starts with a command name and contains a flag. It checks
commands, flags, values and classes, not what a command prints. Release
reports under `doc/release/` are history: only their links are checked.
