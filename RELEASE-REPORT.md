# Release report — rille 0.0.4

Release preparation for `Luna-Flow/rille` version `0.0.4`. Reviewed base:
`8554ad5db1cc7960c6ba01909562d8c73de0e1ba`.

The final HEAD is `3cf7620c543be715a53cb4c1d7cce7fed069a3e3` (the tip of
`release/v0.0.4`). Reviewed base:
`8554ad5db1cc7960c6ba01909562d8c73de0e1ba`.

## Changed files

| File | Change |
| --- | --- |
| `src/cmd/rille/dataset.mbt` | metadata files verified against artifact references before parsing |
| `src/cmd/rille/dataset_integrity_wbtest.mbt` | regression tests for corrupted/absent metadata |
| `src/cmd/rille/release_smoke_wbtest.mbt` | end-to-end CLI smoke tests + policy checks |
| `skill/SKILL.md`, `skill/README.md`, `skill/references/*`, `skill/policy.*.json` | rewritten operational skill bundle |
| `.moonignore` | dev artifacts excluded from the published module |

## Defects fixed

- `findings` and `inspect` parsed `candidates.jsonl`, `entries.jsonl`,
  `diagnostics.jsonl` and `statistics.json` without verifying their raw
  contents against the manifest's `ArtifactRef`. A modified candidate judgment,
  summary, entry or statistic with an unchanged record count was accepted.
  `read_metadata` now builds a path-to-`ArtifactRef` index, requires exactly one
  reference per metadata file, and runs `validate_artifact` before parsing.

## Test counts by target

| Target | Result |
| --- | --- |
| native | 255 passed, 0 failed |
| wasm | 255 passed, 0 failed |
| wasm-gc | 255 passed, 0 failed |
| js | 255 passed, 0 failed |

`moon check --target all --deny-warn` and `moon fmt` are clean.
`moon info` is **NOT_RUN**: the sandbox refuses the process spawn.

## WASM policy smoke-test results

`release_smoke_wbtest.mbt` exercises, end to end and in process:

- `inventory` (schema `rille.inventory/1`);
- scoped `scan` without `--out` (schema `rille.scan/1`);
- persistent evidence `scan --out` (writes `rille.analysis/2`);
- `validate --db` (`ok: true`);
- `findings` (schema `rille.findings/1`);
- cursor pagination (`--limit 1` then `next_cursor` returns a different id);
- `inspect --view summary`, `evidence`, `graph` (schema `rille.inspect/1`);
- the three policy files grant the documented permissions and the query policy
  grants no write access.

## Evaluation validation results

A fresh evidence dataset over `--package walk` was written and fully validated:

- `scan --module . --package walk --profile evidence --out <dir>` — exit 0;
- `validate --db <dir>` — `{"ok":true,"errors":[]}`, exit 0;
- `analysis_key` `analysis-c0dcca1e2bd28e2d425ef0392f9646de3d427250ba7482438e4a5c7e75b8b056`;
- `dataset_id` `dataset-a25d2cc857a429af22c8b4b1efec28005bc336f4e01a173067537ada10036965`.

Previous `rille.analysis/1` results remain under `evaluation/raw/` as
historical evidence. Tool: `moon 0.1.20261126 (ccd306a 2026-11-26)`.

## Package contents

- Module (`moon package --list`, after `.moonignore`): 201 files — `src/`
  packages, `doc/manual`, top-level metadata. `skill/`, `evaluation/`,
  `testdata/`, `scripts/`, `review-*.md`, `Rille-*.md`,
  `implementation-report.md` and `justfile` are excluded.
- Skill bundle: 10 entries, ~22 KB — `SKILL.md`, `README.md`, three policy
  examples, and `references/{commands,workflow,evidence,troubleshooting}.md`.
  `SKILL.md` frontmatter is `name: rille` with a 269-character description.

## Proposed publication commands

```bash
# 1. Module
moon publish

# 2. Verify the executable
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 version

# 3. Skill
moonx moonbit-community/skills \
  --moon-home "${MOON_HOME:-$HOME/.moon}" \
  publish ./skill --version 0.0.4

# 4. Verify the Skill
moonx moonbit-community/skills download Luna-Flow/rille@0.0.4 \
  --extract ./release-verification
```

Full order and failure handling: `RELEASE-CHECKLIST.md`.

## Unresolved blockers

- `moon info` could not run in this environment (sandbox refuses the process
  spawn). Recorded `NOT_RUN`, not counted as PASS.
- The `Luna-Flow` namespace ownership on mooncakes.io was not verified from
  here; the maintainer must confirm before publishing.
- Nothing was published, merged to main, or tagged. Publication awaits
  maintainer approval.
