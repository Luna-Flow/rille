# Troubleshooting

## Exit status

| Status | Meaning | Recovery |
| --- | --- | --- |
| 0 | success | — |
| 1 | internal defect of rille | record the exact command and output; report it |
| 2 | usage error, bad option, ambiguous/unknown selector, stale cursor | re-read the entry name (use `Type::name` for methods), add `--package`/`--file` to disambiguate, or pass the exact `next_cursor` back |
| 3 | a required file or directory cannot be read (missing or policy-denied) | correct the path, or use the policy that grants that operation; widen a policy only within the authorized scope |
| 4 | broken `moon.mod`/`moon.pkg`, parser reports, or invalid dataset | fix the manifest, or run `rille validate --db <dir>` and read the first error |
| 5 | an entry cannot be drawn, or a candidate id is not found | add selectors to disambiguate the entry, or re-read the id from `findings` |
| 125 | `rille_run` refused before starting rille: no mode, an unknown class, a relative path or a missing policy file (one line on stderr) | fix the P00 setup (`commands.md`, "Running the pinned build"); rille did not run |

## Common failure modes

### "budget too small" (nonzero, from a bounded query)

The response cannot fit `--max-output-bytes` (`findings`, `inspect`,
`obligations`, `coverage`, `ledger query`).

- For a paged query: lower `--limit` first; a page that fits is returned with
  its cursor.
- For `inspect --view graph`: reduce `--max-nodes`.
- If one record still cannot fit, read the source directly, or raise
  `--max-output-bytes` within the task's limits.
- rille never silently truncates; a smaller successful response is not returned
  when the full response does not fit `inspect`.

### Unknown command or option on a documented invocation (exit 2)

`obligations`, `coverage` or `ledger` is an unknown command, or
`--format summary`, `--format compact`, `--with-evidence`, `--group-by`,
`--declaration-id` or a second `--id` is refused: the executable is older than
0.0.5. Run `rille_run readonly version`. Anything but `rille 0.0.5 (commit …)`
is G0 `blocked` until the pinned 0.0.5 executable is in place (`commands.md`,
"Running the pinned build"); do not continue with `@0.0.4`.

### Version line says `commit unknown`

The executable was built from a checkout without
`scripts/stamp-build-commit.sh`. Record the commit of the checkout it was
built from (`git rev-parse HEAD` there) next to the version line, or rebuild
after stamping. The published package names its commit.

### Stale cursor (exit 2)

The `next_cursor` was produced against a different dataset snapshot or a
different filter set. Re-run `findings` with the intended filters and a fresh
first page, then follow its cursor.

### Ambiguous entry (exit 2 or 5)

A bare name matches two or more declarations. rille lists the candidates.
Narrow with `--package`, `--file`, or use the exact `Type::name`.

### Policy denial (exit 3)

The policy does not grant the needed read or write.

- A scan writing with `--out` needs the `artifact` policy (write on the
  analysis directory) plus read on the module.
- Querying an existing dataset needs only the `query` policy (read on the
  analysis directory).
- `ledger` commands need the `ledger` class; `ledger validate --module` needs
  the `ledger-module` class, which also reads the module.
- First check that the path is the one the task authorized. Use the policy
  that grants the operation, scoped to that path. Add a path to a policy only
  when it is inside the authorized scope; otherwise report the limitation and
  stop. Never widen a policy to network, environment or process access.

### Partial / failed / not_run entries

A graph that was drawn is not complete coverage. Read the entry `status` and
`reasons`; an unresolved call, unknown target, parser diagnostic or exhausted
budget is recorded there or in the evidence, and the coverage stays `partial`.
Do not report it as complete.

### Candidate ids changed after an edit

Candidate ids are bound to the source snapshot. After editing and rescanning,
compare by rule, summary and sites — not by id.
