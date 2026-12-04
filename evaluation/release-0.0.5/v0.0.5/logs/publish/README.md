# Publication and installed-artifact verification

What was run after the release commit `31c6a9e` (PR #29) was merged: the
publish workflows, the registry smoke test, an end-to-end session with the
published package, the published Skill checked against the tag, and the
documented pinned build of the tag. Each local command keeps its `.cmd`,
`.stdout`, `.stderr` and `.status`. Machine paths are replaced by `<scratch>`
and `~`. These logs were added after the release; they are not part of the
published package or Skill. The summary is the
[release record](../../../../../doc/release/v0.0.5/release-record.md).

| File or directory | What ran | Result |
| --- | --- | --- |
| [`workflow-runs.tsv`](workflow-runs.tsv) | the PR checks, main CI, both dry runs and both publications: run id, workflow, event, commit, conclusion, times | every run `success`; all after the merge on `31c6a9ef5134` |
| [`registry-smoke.stdout`](registry-smoke.stdout) | [`../final/scripts/registry-smoke.sh`](../final/scripts/registry-smoke.sh) `<repo> <scratch> 0.0.5` | 9 of 9 checks pass |
| [`e2e/`](e2e/) | `moonx --experimental-policy <class> Luna-Flow/rille/cmd/rille@0.0.5` on the procedure fixtures, one policy per class (`policies/`) | every step exit 0; the dataset digest is the same before the ledger session and after it |
| [`skill-install/`](skill-install/) | `skills download Luna-Flow/rille@0.0.5` (ZIP and `--extract`) in an empty directory | 66 files, identical in name and content to `skill/` at `31c6a9e`; no symlink; 202,853 bytes |
| [`skill-procedure/`](skill-procedure/) | the installed bundle's `scripts/rille-run.sh` in wasm mode on the published prebuilt `rille.wasm` (its SHA-256 checked against the registry's), on the installed bundle's fixtures | every step exit 0; a scan under the readonly policy exits 3 |
| [`pinned-build/versions.txt`](pinned-build/versions.txt) | "Running the pinned build" of `skill/references/commands.md`: clone of tag `v0.0.5`, stamp, release builds of wasm and native | both builds and `moonx …@0.0.5` print `rille 0.0.5 (commit 31c6a9ef5134f97c483dbbc9a434fc3d1f7c3270)` |

`e2e/` steps: `01` inventory summary, `02` scan with `--profile evidence`
into the dataset, `03` compact findings with evidence, `04` inspect (evidence
view) of the `twice_mutable` candidate, `05` its `remove_repeated_condition`
plan (`incomplete`; `transformation_correctness` unknown), `06` coverage by
status, `07` validate, `10`–`17` a ledger session (init, annotate, claim, an
`inconclusive` analyzer-fact record, an `unknown`/`unresolved` decision,
validate with and without `--module`, query), `18` validate again. The
inputs are in `e2e/input/`.

Two attempts failed before the logged runs, and both were repeated:

- `moonx Luna-Flow/rille/cmd/rille@0.0.5 version` right after the publish
  workflow ended said `Prebuilt wasm asset does not exist`. The registry builds
  that asset after the upload; a minute later its digest was served and every
  run passed.
- The first ledger session removed the empty ledger directory before
  `ledger init`; `moonrun` resolves every policy root when it starts, so each
  command failed to load the policy. The documented session creates the
  directory empty first; with it, the session logged here passed.

The publish logs themselves are on GitHub under the run ids in
`workflow-runs.tsv`. From them: the package dry run and the publication
stamp `31c6a9ef5134f97c483dbbc9a434fc3d1f7c3270`, pass 511 of 511 tests and
the check of the packaged archive; the dry run stops before `moon publish`,
and the publication ends `Server status: 200 OK`. The Skill validation run
checks the version, the bundle and the 32 documentation facts and ends `dry
run: bundle verified, publishing nothing`; the publication ends `Published
Luna-Flow/rille@0.0.5`.
