# Release report — rille 0.0.4

Release preparation for `Luna-Flow/rille` version `0.0.4`, tested at source
revision `775938f7450450cef6f96c8f2082b979506838d1` (tip of `release/v0.0.4`).
Reviewed base: `8554ad5db1cc7960c6ba01909562d8c73de0e1ba`.

The commits on top of that revision add this report, the release checklist and
the release evaluation artifacts only: no `src/` file, test, manifest or Skill
file changes. Apart from these two Markdown files, the published module is
identical to that revision.

## Changed files

| File | Change |
| --- | --- |
| `src/cmd/rille/dataset.mbt` | metadata files verified against artifact references before parsing |
| `src/cmd/rille/dataset_integrity_wbtest.mbt` | regression tests for corrupted/absent metadata |
| `src/cmd/rille/release_smoke_wbtest.mbt` | in-process end-to-end CLI smoke tests + policy checks |
| `evaluation/release-0.0.4/{manifest.json,README.md,wasm-smoke.mbtx}` | reproducible `rille.analysis/2` dataset, its identity, and a real moonrun policy smoke test |
| `skill/SKILL.md`, `skill/README.md`, `skill/references/*`, `skill/policy.*.json` | rewritten operational skill bundle |
| `.moonignore` | dev artifacts excluded from the published module |
| `RELEASE-CHECKLIST.md`, `RELEASE-REPORT.md` | release workflow and this report |

## Defects fixed

- `findings` and `inspect` parsed `candidates.jsonl`, `entries.jsonl`,
  `diagnostics.jsonl` and `statistics.json` without verifying their raw
  contents against the manifest's `ArtifactRef`. A modified candidate judgment,
  summary, entry or statistic with an unchanged record count was accepted.
  `read_metadata` now builds a path-to-`ArtifactRef` index, requires exactly one
  reference per metadata file, and runs `validate_artifact` before parsing.

## Final CI at the tested revision

| Check | Result |
| --- | --- |
| `moon fmt --check` | exit 0 |
| `moon check --target all --deny-warn` | exit 0 |
| `moon test --target native --deny-warn` | 255 passed, 0 failed |
| `moon test --target wasm --deny-warn` | 255 passed, 0 failed |
| `moon test --target wasm-gc --deny-warn` | 255 passed, 0 failed |
| `moon test --target js --deny-warn` | 255 passed, 0 failed |

## WASM policy smoke-test results

`evaluation/release-0.0.4/wasm-smoke.mbtx` runs the compiled CLI through the
moonrun policy mechanism (`moon run --wasm-policy <policy> src/cmd/rille ...`)
with an analysis directory outside the module root, and asserts process exit
codes. Run on this tree it exits 0 with every check passing (the script itself
is an evaluation artifact committed alongside this report):

| Check | Policy | Expected exit | Observed |
| --- | --- | --- | --- |
| `version` | readonly (read module) | 0 | PASS |
| `inventory --module <root>` | readonly | 0 | PASS |
| `scan --profile structural` (no `--out`) | readonly | 0 | PASS |
| `scan --profile evidence --out <analysis>` | artifact (read module + dataset, write dataset) | 0 | PASS |
| `validate --db <analysis>` | query (read dataset) | 0 | PASS |
| `findings --db <analysis> --limit 2` | query | 0 | PASS |
| `inspect --view summary` | query | 0 | PASS |
| `inspect --view evidence` | query | 0 | PASS |
| `inspect --view graph` | query | 0 | PASS |
| `scan --out <denied>` | readonly (no write) | 3 (denied write) | PASS |
| `inventory --module <root>` | query (no module read) | 3 (denied read) | PASS |

The in-process `release_smoke_wbtest.mbt` still covers the remaining surface:
`rille.inventory/1` and `rille.scan/1` schemas, cursor pagination
(`--limit 1` then `next_cursor`), `rille.findings/1` and `rille.inspect/1`
schemas, and that the three shipped policy files grant the documented
permissions and the query policy grants no write access.

## Evaluation validation results

Reproducible `rille.analysis/2` artifacts are committed under
`evaluation/release-0.0.4/` (see its `README.md` for the commands):

- source revision `d126750aadd99ab2f14c2fee4d9e85c2f1241959`;
- `moon run src/cmd/rille scan --module . --package walk --profile evidence
  --out <dir>` — exit 0;
- `moon run src/cmd/rille validate --db <dir>` — `{"ok":true,"errors":[]}`, exit 0;
- `analysis_key` `analysis-c0dcca1e2bd28e2d425ef0392f9646de3d427250ba7482438e4a5c7e75b8b056`;
- `dataset_id` `dataset-14d50db79d55e57bb5f986ac03b3ff772534839e55b83b2e63fd9aa0ca7766e4`;
- `source_snapshot_id` `snapshot-5b2738e8a30d20b63b6353d2f48fdac8842bfb5c1ea0c03b54881a0e4f1bbd47`.

Tool: `moon 0.1.20261126 (ccd306a 2026-11-26)`. Previous `rille.analysis/1`
results remain under `evaluation/raw/` as historical evidence.

## Package contents

- Module (`moon package --list`, after `.moonignore`): 200 files — `src/`
  packages, `doc/manual`, top-level metadata. `skill/`, `evaluation/`,
  `testdata/`, `scripts/`, `review-*.md`, `Rille-*.md`, `implementation-report.md`
  and `justfile` are excluded.
- Skill bundle: 10 entries, ~22 KB — `SKILL.md`, `README.md`, three policy
  examples, and `references/{commands,workflow,evidence,troubleshooting}.md`.
  `SKILL.md` frontmatter is `name: rille` with a 269-character description.

## Publication

Released on 2026-12-03 from `main`:

| Artifact | Coordinate | How |
| --- | --- | --- |
| Module | `Luna-Flow/rille@0.0.4` | `publish-package` workflow, run `47039258256`, organisation secret `LUNA_MOONCAKE` |
| Skill | `Luna-Flow/rille@0.0.4` | `publish-skill` workflow, run `47039904073`, same secret |
| Tag | `v0.0.4` → `ec895ad6bb55c3d5c84123c029438fcb691907b6` | annotated tag, `rille 0.0.4` |

Both artifacts belong to the `Luna-Flow` namespace, so both are published by
`workflow_dispatch` jobs that write the organisation credential into
`~/.moon/credentials.json` for the duration of the job. A local `moon publish`
or `moonx moonbit-community/skills publish` runs as the logged-in account
(`KCN-judu`): the module upload is rejected with `403 User mismatch`, and the
skill would be published under the wrong owner. Each job was run with its
validation input first (`dry_run=true`). Commands and verification steps:
`RELEASE-CHECKLIST.md`.

## Resolved and not-run checks

- **The local `moon publish --dry-run` 403 no longer blocks the release.** The
  server answered `403 User mismatch: The username in the module config file
  (Luna-Flow) does not match the authenticated user's username (KCN-judu)` for
  the local account. The `publish-package` workflow publishes with
  `LUNA_MOONCAKE` instead: its dry run ends with `Server status: 202 Accepted`
  and its publish run with `Server status: 200 OK`.
- **`moon info` runs in CI.** The `public interface` step of `ci.yml` runs it and
  ends with `Finished. moon: no work to do`, so no `.mbti` file changed. It stays
  `NOT_RUN` locally, where the command is not on the process-spawn allowlist and
  is refused with `Sandbox policy blocked process spawn` /
  `@process.run(): Permission denied`.
- **`moon package --dry-run` is NOT_RUN.** The tool answers `dry-run is not
  implemented for package`; `moon package --list` (200 files) and the publish
  dry-run's packaged-zip validation were used instead.
