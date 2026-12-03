# rille skill: sandbox policies

`policy.readonly.example.json` allows reading one module and nothing else.
Use it for `inventory`, `scan` without `--out`, `findings`, `inspect`,
`graph`, `audit` and `parse`.

`policy.artifact.example.json` additionally allows writing one explicit
analysis directory. Persistent analysis requires both an explicit `--out
<dir>` on `scan` and a write permission in the policy. Replace the absolute
paths before use.

The policies turn every other capability off: no network, environment or
process access. A denied read is reported as an unreadable input (exit 3),
never hidden.
