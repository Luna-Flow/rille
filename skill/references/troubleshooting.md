# Troubleshooting

## Exit status

| Status | Meaning | Recovery |
| --- | --- | --- |
| 0 | success | — |
| 1 | internal defect of rille | record the exact command and output; report it |
| 2 | usage error, bad option, ambiguous/unknown selector, stale cursor | re-read the entry name (use `Type::name` for methods), add `--package`/`--file` to disambiguate, or pass the exact `next_cursor` back |
| 3 | a required file or directory cannot be read (missing or policy-denied) | add the absolute path to the policy's `fs.read`, or correct the path |
| 4 | broken `moon.mod`/`moon.pkg`, parser reports, or invalid dataset | fix the manifest, or run `rille validate --db <dir>` and read the first error |
| 5 | an entry cannot be drawn, or a candidate id is not found | add selectors to disambiguate the entry, or re-read the id from `findings` |

## Common failure modes

### "budget too small" (nonzero, from `findings` or `inspect`)

The response cannot fit `--max-output-bytes`.

- For `inspect --view graph`: reduce `--max-nodes`.
- Otherwise: raise `--max-output-bytes` within the task's limits.
- rille never silently truncates; a smaller successful response is not returned
  when the full response does not fit `inspect`.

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
- Add the missing absolute path to the policy; do not widen the policy to
  network, environment or process access.

### Partial / failed / not_run entries

A graph that was drawn is not complete coverage. Read the entry `status` and
`reasons`; an unresolved call, unknown target, parser diagnostic or exhausted
budget is recorded there or in the evidence, and the coverage stays `partial`.
Do not report it as complete.

### Candidate ids changed after an edit

Candidate ids are bound to the source snapshot. After editing and rescanning,
compare by rule, summary and sites — not by id.
