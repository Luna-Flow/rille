# Rille v0.0.5: release record

Released on 2026-12-04 from `31c6a9e` on `main`. The package and the Skill are
both published, and both were checked as installed from the registry. This
record was added after the release, in a documentation-only commit. That
commit is not what was published: the published package, the Skill and the
tag are all at `31c6a9e`.

Status words: PREPARED (made, not yet in use), PUBLISHED (in the
registry or on GitHub), VERIFIED (checked as a user receives it), NOT_RUN.
Nothing is BLOCKED.

| Item | Value | Status |
| --- | --- | --- |
| Release version | `0.0.5`: `moon.mod`, `rille version`, every producer, the Skill | VERIFIED |
| PRs | [#28](https://github.com/Luna-Flow/rille/pull/28) (the 0.0.5 work, squash `3fbcdd9`); [#29](https://github.com/Luna-Flow/rille/pull/29) (the obligation-planner relation check, version bump, documentation, release gate) | PUBLISHED |
| Release commit | `31c6a9ef5134f97c483dbbc9a434fc3d1f7c3270` (squash of #29); its tree is that of the reviewed head `8be80bc` | PUBLISHED |
| Release tag | `v0.0.5`, annotated (`f0db129`), on `31c6a9e` | PUBLISHED |
| PR checks | `moonbit` [47242406554](https://github.com/Luna-Flow/rille/actions/runs/47242406554) success; `docs / check` [47242407060](https://github.com/Luna-Flow/rille/actions/runs/47242407060) success | VERIFIED |
| Main CI | `ci` [47252095954](https://github.com/Luna-Flow/rille/actions/runs/47252095954) success | VERIFIED |
| Documentation CI | `Docs` [47252096640](https://github.com/Luna-Flow/rille/actions/runs/47252096640) success | VERIFIED |
| Four-target tests | 511/511 on each of native, wasm-gc, js and wasm ([release gate](../../../evaluation/release-0.0.5/v0.0.5/logs/release/README.md), same tree); 511/511 in main CI and in both package workflows | VERIFIED |
| Documentation facts | 32/32 hold: release gate, CI, Skill workflows | VERIFIED |
| Documentation mutations | 64/64 killed in CI on the PR and on `main` | VERIFIED |
| Package dry run | [47252392964](https://github.com/Luna-Flow/rille/actions/runs/47252392964) success; stamped `31c6a9e`, stopped before `moon publish` | VERIFIED |
| Skill dry run | [47252396628](https://github.com/Luna-Flow/rille/actions/runs/47252396628) success; bundle verified, nothing published | VERIFIED |
| Package publish | [47252631677](https://github.com/Luna-Flow/rille/actions/runs/47252631677) success; `Luna-Flow/rille@0.0.5` | PUBLISHED |
| Registry artifact | `Luna-Flow/rille/cmd/rille@0.0.5`; prebuilt `https://download.mooncakes.io/prebuild/Luna-Flow/rille@0.0.5/cmd/rille/rille.wasm`, SHA-256 `42ae57ec…267d`, matching the registry's digest | VERIFIED |
| Registry smoke test | 9/9 checks; end to end (inventory, scan, compact findings with evidence, inspect, obligations, coverage, validate, a ledger session) every step exit 0, dataset unchanged by the ledger | VERIFIED |
| Skill publish | [47253144519](https://github.com/Luna-Flow/rille/actions/runs/47253144519) success; `Luna-Flow/rille@0.0.5` | PUBLISHED |
| Installed Skill check | downloaded bundle: 66 files, identical to `skill/` at the tag; 55 relative links resolve; the 5 policy examples parse; `rille_run` in wasm mode on the published `rille.wasm` runs the documented commands, and a scan under the readonly policy exits 3 | VERIFIED |
| Pinned tag build | clone of `v0.0.5`, `scripts/stamp-build-commit.sh`, wasm and native release builds: both print `rille 0.0.5 (commit 31c6a9e…)`, the same line as `moonx …@0.0.5 version` | VERIFIED |
| GitHub release | [Rille v0.0.5 — Evidence-Guided Software Engineering](https://github.com/Luna-Flow/rille/releases/tag/v0.0.5), on tag `v0.0.5` | PUBLISHED |

The logs are in
[`evaluation/release-0.0.5/v0.0.5/logs/publish/`](../../../evaluation/release-0.0.5/v0.0.5/logs/publish/README.md).

## Version references

Each hit of `git grep -E '0\.0\.4|0\.0\.5|unreleased|pre-release|working.tree'`
was classified before it was edited:

| Category | Treatment |
| --- | --- |
| 1. Current product version (`moon.mod`, `rille_version`) | updated to `0.0.5` |
| 2. Current installation instructions (README, manual, Skill) | updated to `@0.0.5` and to the pinned build of tag `v0.0.5` |
| 3. Historical release information (CHANGELOG entries, earlier reports) | kept; the reports under `doc/release/v0.0.5/` carry a "historical record" note |
| 4. Historical experiment configuration (`evaluation/`, logs, the pinned 0.0.4 baseline) | kept |
| 5. Compatibility fixtures (`0.0.4-test` producer strings in `src` tests) | kept |
| 6. Expected producer output (examples of the producer line) | updated to `rille 0.0.5 (commit <hash>)` |
| 7. Version-specific capability statements ("new in 0.0.5", "refused by `@0.0.4`") | rewritten for what 0.0.5 actually adds |

## Not run

- At the release commit, the identity mutants and the seven fixture mutants.
  They ran at the [correctness closure](correctness-closure-report.md)
  (`732629e`); since then the mutated code changed only by the relation check
  in the obligation planner's evidence set, which has its own regression. The
  64 documentation mutations ran in CI.
- The full manual site build, for the reason recorded in the final
  engineering closure. The catalog check passes.
- The external agent benchmark: a paid experiment, not authorized.

## Known limitations

- No command certifies that a transformation is correct.
  `transformation_correctness` stays unknown in every plan, and a reviewed
  `proven` claim in the ledger is not a certificate.
- The native build enforces no policy; only the wasm build under `moonrun`
  (or `moonx --experimental-policy`) is sandboxed.
- An item with several `#cfg` attributes, one of them unreadable, is treated
  as unknown even when another excludes it.
- An expansion whose start is shared by two declarations stays unowned.
- The documentation checker recognizes invocations as text.
- Right after a package publication the registry may not yet serve the
  prebuilt wasm; `moonx` then says `Prebuilt wasm asset does not exist` until
  it does.
- Translation debt in the manual catalogs: `zh_CN` 743 of 1,014 entries
  translated (10 fuzzy, 261 untranslated), `ja_JP` 638 of 1,014 (8 fuzzy, 368
  untranslated). This release added 13 entries per locale and made 4 (`zh_CN`)
  and 3 (`ja_JP`) fuzzy.
- 0.0.5 reads datasets written by 0.0.4; 0.0.6 will not (see the
  [release lifecycle](../../manual/release-lifecycle.md)).
