# Release 0.0.4 evaluation artifacts

Reproducible `rille.analysis/2` release evaluation and the real WASM policy
smoke test. Historical `rille.analysis/1` results stay under `evaluation/raw/`.

## Source revision and tool

| Item | Value |
| --- | --- |
| Source revision (`module_commit`) | `d126750aadd99ab2f14c2fee4d9e85c2f1241959` |
| Tool | `moon 0.1.20261126 (ccd306a 2026-11-26)` |
| Analyzer version | `0.0.4` |
| Schema | `rille.analysis/2` |

## Commands

```bash
# persistent evidence dataset over package walk
moon run src/cmd/rille scan --module . --package walk \
  --profile evidence --out <analysis-dir>

# full validation
moon run src/cmd/rille validate --db <analysis-dir>
```

The same commands run against the published executable:

```bash
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 \
  scan --module . --package walk --profile evidence --out <analysis-dir>
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 \
  validate --db <analysis-dir>
```

## Identity

| Field | Value |
| --- | --- |
| `analysis_key` | `analysis-c0dcca1e2bd28e2d425ef0392f9646de3d427250ba7482438e4a5c7e75b8b056` |
| `dataset_id` | `dataset-14d50db79d55e57bb5f986ac03b3ff772534839e55b83b2e63fd9aa0ca7766e4` |
| `source_snapshot_id` | `snapshot-5b2738e8a30d20b63b6353d2f48fdac8842bfb5c1ea0c03b54881a0e4f1bbd47` |

Validation: `rille validate --db <analysis-dir>` → `{"ok":true,"errors":[]}`.

## WASM policy smoke test

`wasm-smoke.mbtx` drives the compiled CLI through the moonrun policy mechanism
(`moon run --wasm-policy <policy> src/cmd/rille ...`), not through an in-process
call, with the analysis directory outside the module root. It writes one policy
per scenario and asserts the process exit code of every command.

```bash
mbtx evaluation/release-0.0.4/wasm-smoke.mbtx [<module-root> [<working-root>]]
```

Without arguments the module root is the current directory and the working root
is a fresh host temporary directory (`<working-root>/analysis`,
`<working-root>/policies`). Verified at source revision
`775938f7450450cef6f96c8f2082b979506838d1` — the script exits 0 and every check
passes:

| Check | Policy | Expected exit | Observed |
| --- | --- | --- | --- |
| `version` | readonly | 0 | PASS |
| `inventory --module <root>` | readonly | 0 | PASS |
| `scan --profile structural` (no `--out`) | readonly | 0 | PASS |
| `scan --profile evidence --out <analysis>` | artifact (read+write) | 0 | PASS |
| `validate --db <analysis>` | query (read dataset) | 0 | PASS |
| `findings --db <analysis>` | query | 0 | PASS |
| `inspect --view summary/evidence/graph` | query | 0 | PASS |
| `scan --out <denied>` | readonly (no write) | 3 | PASS |
| `inventory --module <root>` | query (no module read) | 3 | PASS |

The last two are the denials: the readonly policy permits reads of the module
but no write, so `scan --out` fails with `rille` exit code 3, and the query
policy permits reads of the dataset only, so `inventory` on the module fails
with exit code 3.

## Files

| File | SHA-256 |
| --- | --- |
| `manifest.json` | `f631266a9b54cb9197e5d51b64ce30a08f0826716d47b63c502c7fa7cd73d640` |
| `wasm-smoke.mbtx` | `1e0999da14243d6291372c87ccf1dbcca47b29adc508ac52815812d6add82f37` |

`manifest.json` is a verbatim copy of the validated dataset's manifest; its
`artifacts` array lists the SHA-256, byte length and record count of every
dataset payload.
