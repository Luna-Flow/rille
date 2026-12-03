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

## Reading failures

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
