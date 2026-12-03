# rille skill

An operational contract for using `rille` as an LLM tool: decision graphs,
scoped static analysis, bounded candidate queries and local semantic evidence
over MoonBit repositories.

`SKILL.md` is the concise contract. `references/` holds the detailed
specifications.

## Policies

Replace the absolute paths before use. Every policy turns off capabilities it
does not name: no network, environment or process access.

| Policy | Reads | Writes | For |
| --- | --- | --- | --- |
| `policy.readonly.example.json` | the module | — | `inventory`, stdout `scan`, `graph`, `audit`, `parse` |
| `policy.query.example.json` | one analysis directory | — | `findings`, `inspect`, `validate` (they read the dataset directory, not the module) |
| `policy.artifact.example.json` | the module and the analysis directory | one analysis directory | `scan --out <dir>` |

The `query` policy deliberately does **not** grant write access: querying a
dataset is read-only. The `artifact` policy grants write access only to the
analysis directory, never to the module.

A scan writes persistent artifacts only with an explicit `--out <dir>` and a
policy that allows that write.

## Invocation

```bash
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 \
  <command> [args...]
```

Use absolute paths in the policy file. Prefer a pinned version (`@0.0.4`) over
`@latest`.

Test a dataset that lives outside the module root with the `query` policy: the
policy reads the analysis directory, not the module.
