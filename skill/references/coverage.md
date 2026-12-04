# Coverage: what was accounted for, and what was not

Every report separates these buckets, and their sum must equal the selected
count:

| Bucket | Meaning |
| --- | --- |
| complete | the selected declaration was analysed |
| partial | analysed with a stated limitation |
| failed | selected, attempted, and failed with a diagnostic |
| not_run | selected and never attempted |
| excluded | not in the denominator at all: test files, target-excluded files, packages without a package config |

`inventory --format summary` prints the accounting
(`discovered = selected + excluded`, `requested = complete + partial + failed +
not_run`), the exclusions by reason, the diagnostics by kind and
`complete_claim`, which is `discovery_incomplete` when the source discovery
itself was incomplete. Never report `all_files_known` when that field says
otherwise.

## The scan's claim and the full trace

A scan's `coverage` object (and `rille coverage`) counts the entry records
against the selection the scan recorded, not against the records it produced.
`records_match_selection` says every selected declaration has exactly one
record; `invariant_ok` is only the bucket arithmetic and is not a coverage
claim. Report `complete_claim` as it is:

| `complete_claim` | Meaning |
| --- | --- |
| `complete_known_scope` | every selected declaration completed, and discovery listed every directory and read, parsed and targeted every file |
| `discovery_incomplete` | a directory could not be listed or classified (`discovery_failures`), or a file or package config could not be read, parsed or targeted (`declaration_gaps`): declarations may be missing from the selection |
| `partial` | the selection is fully known, but some record is partial, failed or not run |
| `unknown` | the dataset did not record its selection or discovery, or the records do not match the selection one to one |

The scan summary (`scan --format summary`) lists the first 20 non-complete
entries under `failures` and counts the rest in `failures_omitted`; the rest
are never dropped. The `coverage` command's summary lists none: it carries
counts only, including `discovery_failures_count` and
`declaration_gaps_count`. Page them with `rille coverage --db <dir> --status partial|failed|not_run`
(`--limit`, `--cursor`, `--max-output-bytes` as in `findings`). A page carries
only the counts, the checks, `complete_claim` and the number of discovery
failures and declaration gaps, so its size does not grow with the module; the
per-package, per-reason, per-kind and per-status counts are paged separately
with `--group-by package|reason|declaration-kind|status`, in key order, with
their own cursor (an entry cursor is refused there, and the other way round).
Each trace has
the exact declaration, file, start, target, status, reasons, per-stage
(`structural`, `resolution`, `semantic`) status and a `selector`. To retry one
entry, pass that selector to `scan --declaration-id` with a fresh `--out`: it
is bound to the source snapshot and target, so a changed module or another
target is refused instead of selecting a different declaration. Never edit
the old dataset.

## Reading failures

- Discovery failures and declaration gaps are about the module's files and
  package configs; failed entries are selected declarations whose analysis
  failed. They are counted separately and are never added together. The
  `coverage` page carries only the counts of the first two
  (`discovery_failures_count`, `declaration_gaps_count`); their items are in
  the scan summary and the dataset's inputs.

- A failed package keeps its reason and diagnostic; it is not omitted.
- An `extern` or unsupported declaration is not complete.
- A missing Git commit is not a failed scan; it leaves the module identity
  unknown and must be reported as such.
- Target substitution is never allowed: report `NOT_RUN` for a target that was
  not run.

## Saturation

Stop when the defined queue is empty, or when every remaining candidate is
`deferred` with a recorded limitation. Do not stop because an arbitrary count
was reached, and do not claim exhaustion from a nominal budget. Report:

- candidates and distinct sites investigated, deferred and unexamined;
- files never read, and why;
- the number of failed and partial entries, with their diagnostics;
- what a rescan of the affected scope would settle.

A file that was read is not a behavior that was covered. Coverage is a property
of the claims you checked, not of the bytes you loaded.
