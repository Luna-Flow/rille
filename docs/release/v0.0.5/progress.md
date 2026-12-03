# Rille v0.0.5 — progress register

Stage, commit, the tests that actually ran, the exact command, its status, the
unresolved issue and the next action. A target that could not run is
`NOT_RUN`, never `PASS`. Commit SHAs are filled when the stage lands.

| Stage | Commit | Status | Evidence | Next action |
| --- | --- | --- | --- | --- |
| D0 | `49f36f0` | PARTIAL | `zh_CN` catalog: 117 msgstr for `manual/index.md`, `tutorial/workflow.md`, `tutorial/cmd/rille.md`, `design/evidence.md`; the motivating example module, the Chinese research summary and the real 0.0.4 CLI evidence are not delivered (R1-F reopens this) | R1-F |
| S0 | `5f4aa3a` | PASS | `evaluation/release-0.0.5/baseline/`: release worktree `ec895ad`, `moon check --target all` exit 0, 255/255 tests on native, wasm-gc, js and wasm; scan 16,321 B, findings 2,024 B with 2 repeated package and 2 repeated file strings, 3/3 findings without a span, inspect evidence 15,653 B; `moonbitlang/core` workload NOT_RUN | S1 |
| S1 | `5b6b623` | PASS | `scan --format summary` 1,151 B (was 15,908 B), `inventory --format summary` 576 B (was 16,962 B), `findings --format compact` 2,949 B with 3 exact first sites instead of 3 x 3,391 B inspects, `--group-by rule` 415 B, `--with-evidence` 10,182 B for 3 candidates instead of 46,959 B of inspects; 283/283 tests at that commit | R1-A (inspect budget regression) |
| S2 | `2be0c9c` | PASS | `src/ledger` (model, codec, replay, validate, query) and `rille ledger init/annotate/claim/record/decide/query/validate`; the ledger tests listed with R1-B/R1-C/R1-D/R1-E | R1-B..E (P0 defects found in review) |
| S3 | `9bdff7b` | PARTIAL | SKILL.md protocol section, `references/{triage,verification,claims,transformations,coverage}.md`, `examples/ledger-session.md`; the verification fixture is not self-contained and the protocol wording is corrected by R1-F | R1-F |
| R1-A | `e01a929` | PASS | `check_inspect_response_budget` shared by one id and the batch envelope; canonical id resolution before duplicate detection; 1..32 ids and positive node/byte limits; `span_of` rejects reversed spans, required arrays are typed and present. Reproduced before the fix: `inspect --max-output-bytes 40` returned 15,653 bytes. After: 15,653 B fails at 15,652, succeeds unchanged at 15,653 and 15,654. 308/308 tests on wasm-gc, native, js, wasm | R1-B |
| R1-B | this commit | PASS | `require_ledger_identity` on every load/query/append/validate (dataset id, source snapshot, analysis key); append is replay → validate → build → replay with the proposed event → validate → write, and `replay` no longer mutates state in the event builders; annotations and every historical decision are validated, not only the latest; explicit validate also runs the full dataset validator; cited analyzer records are resolved from the real evidence artifacts and the referenced artifacts are read by exact path, missing/unreadable is an error. Reproduced negatives before the fix: a ledger opened against another dataset passed query; now query, annotate and claim are refused, a forged snapshot is refused, unknown annotation/claim candidates, a non-source location, a reversed location, an unknown analyzer id and a cross-claim analyzer record are all refused with the ledger's digest unchanged. 312/312 tests on wasm-gc, native, js, wasm | R1-C |
| R1-C | this commit | PASS | `checked_ledger_paths` (normalized components, no `.`/`..`/empty/backslash/drive/NUL, both absolute or both relative, no containment either way) runs before any read or write of every action; event files must be named `events/NNNNNNNNNNNN.json` and carry that sequence (stray, short, renamed, duplicate names refused); artifacts are read only by exact reference, duplicate refs and non-lowercase-hex digests are refused, files are decoded as UTF-8 (binary refused), and a missing/unreadable file is an error while a zero-byte file is valid only with the empty digest. Tests: db vs `db/ledger`, reverse containment, `./` and `../` aliases, mixed absolute/relative, backslash, drive, no creation on rejection, rename/stray/short event names, nested artifact, missing vs empty vs wrong digest vs binary, duplicate refs, uppercase digest; 317/317 tests on four targets. Symlink isolation and policy smoke tests are NOT_RUN (no canonicalize API here, policy invocation not available) | R1-D |
| R1-D | this commit | PASS | `EvidenceRelation` (`supports`/`contradicts`/`inconclusive`) is required on every evidence event; `source_refs` and a `counterexample` key are required (missing key rejected, explicit null = none); a counterexample is a `{input, expected, observed, target, assumptions}` object with differing expected/observed and refuses non-finite numbers; a support cannot carry a witness, a contradiction needs a witness or a source reference, `compile_check`/`differential_test`/`benchmark` need a result artifact, and a method label alone is refused. Decisions: `proven` needs a supporting record, `refuted` a concrete contradicting one, `unknown` may cite inconclusive records or none; all history is checked; queries expose `reviewed_claim_judgment` with `provenance: agent_submitted`. Tests: missing/empty/null counterexample, witness on a support, bare contradiction, identical expected/observed, null expected accepted, unknown relation, missing reference, inconclusive-only proof, support-only refutation, compile-check without artifact, event id stable under reordered keys; 322/322 tests on four targets | R1-E |
| R1-E | this commit | PASS | Query selection is exact: `--state` compares candidate state and excludes source-only rows; `--kind` keeps candidate rows with a link of that kind, shows only those claims, and matches source-only claims on their own kind; `--id` selects a candidate, a linked claim (projected to it) or a source-only claim, refuses an id that names both, and reports a missing id as `NotFound`. Each candidate row carries `latest_claim_decision` naming its claim, never an aggregate judgment; every decision shows `reviewed_claim_judgment` with `agent_submitted` provenance and its `seq`. The index (candidate -> claims, source-only list) is built once per replay; the cursor digest is a framed encoding with presence tags; 1000 candidates + 500 claims page correctly in tens and concatenate to the full order. 330/330 tests on four targets | R1-F |
| R1-F | — | NOT_STARTED | SKILL wording, verification fixture, D0 completion | R1-F |
| S4 | — | NOT_STARTED | no per-entry failure trace, no `--declaration-id` fallback, no before/after failed count; `scan --format summary` reports the existing diagnostic counts only | S4 |
| S5 | — | NOT_STARTED | no `src/obligation`, no `rille obligations`; `transformation_correctness` stays `unknown` | S5 |
| S6 | — | NOT_STARTED | `src/semantic` and `src/evidence` unchanged: no Bool substitution, no path facts | S6 |
| S7 | — | NOT_STARTED | blocked on R1-B..F and S4-S6; the earlier 297/297 run is superseded by the 308/308 R1-A run | S7 |

## Environment

- Worktree: this checkout, branch `milestone/v0.0.5`.
- Released baseline: `v0.0.4`, commit `ec895ad6bb55c3d5c84123c029438fcb691907b6`,
  in the pinned worktree `scratch/baseline-worktree`.
- Toolchain: recorded in `evaluation/release-0.0.5/baseline/measurements.json`
  (`moon_version_all`).
- The reference workload `moonbitlang/core@889712cf` is not available offline,
  so it is `NOT_RUN`; the checked-in acceptance fixtures and this repository are
  the measured workloads.

## Gates

- Each stage runs `moon check --target all` and `moon test` for the supported
  targets before its commit. `moon info` is not a command this harness may
  start; `moon check` refreshes `pkg.generated.mbti` and `git diff` is the
  interface evidence.
- No stage merges, tags or publishes anything.
