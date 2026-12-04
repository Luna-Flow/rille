---
name: rille
description: Follow deterministic procedures for auditing, simplifying and refactoring MoonBit programs using Rille decision graphs, bounded evidence queries, exact source sites, independent probes and an investigation ledger. Use for ad hoc branches, redundant guards, invariants, function extraction, abstraction design, loop fusion and regression investigation.
---

# Rille operating handbook

**READ THIS FIRST.** This is an operating procedure, not a catalog of suggestions. Use the quick-reference table below, follow the selected procedure in order, and record the result of each gate. If a required result is unavailable, take its stated failure branch. Never silently skip a gate. Rille is an evidence-guided assistant to the investigator, not an automatic optimizer or a patch verifier.

## 0. Non-negotiable boundaries

- Structural candidates are hypotheses, not bugs. A decision graph is a syntax-derived, ordered tree with bounded call expansion, not a general CFG, SSA, alias analysis, complete execution trace or proof of reachability.
- Distinguish site from occurrence: a site may be reached through several expanded roots. Bind each investigation to the source snapshot, target, declaration and exact site. Never transfer IDs across snapshots.
- `predicate_equivalence` is global over every exact site in one finite immutable-Boolean model. The current corrected model is `semantic-local/4`. Local path propositions are separate, site-scoped statements. Withdrawn models `/2` and `/3` cannot establish current predicate equivalence. Never turn an unreachable path into a positive implication.
- `same_condition_text`, `same_lexical_bindings`, `same_reaching_definition`, `value_stability`, `same_region_kind`, `same_effect_kinds` are observations of their own named properties only. `same_runtime_value`, `region_compatibility`, `behavior_equivalence` are not established by this release. Equal shapes/effect kinds do not prove behavior or order. Unknown is unresolved, not false and not harmless.
- `obligations` is a checklist. Only two row types can currently be discharged by the analyzer: global predicate equivalence for `remove_repeated_condition`, and exact-site `path_unsatisfiable` for `remove_unreachable_branch`. The investigator must independently resolve the other applicable obligations. A machine `incomplete` plan is not a prohibition on isolated experimental patches; it is a prohibition on claiming proof. A refuted required obligation blocks that specific proposal. No command certifies a transformation. Never change stored evidence to make a plan pass.
- Audit-only means no production-source edit. Create probes in an authorized scratch/worktree location. Do not change public API, contract, target, dependencies or workload to make a probe pass. Never publish, merge, tag, or widen filesystem policy without authorization.

## 1. PRE-FLIGHT (P00) — always execute

1. Record task, authorized scope, audit vs patch mode, target(s), time/output budget, repository revision and dirty state. Record tool version/build revision and installed MoonBit toolchain. If revision unknown, say so; do not invent it.
2. Select the executable. The operating version is exactly `0.0.5`: the published `Luna-Flow/rille/cmd/rille@0.0.5`, and for the procedures the pinned executable built from the release tag `v0.0.5` ([commands](references/commands.md#running-the-pinned-build)). Once step 3 has set up the runner, run `rille_run readonly version` and record its line. It must read `rille 0.0.5 (commit <hash>)`; record the version and the build commit, or `commit unknown` together with the tag commit you recorded when building. Record also the analyzed repository revision (step 1), the target, and the execution mode: wasm with its policy directory, or native, where no policy is enforced. Any other version is G0 `blocked`. Never fall back to 0.0.4, silently or otherwise: it lacks compact findings, `coverage`, `obligations` and `ledger`. Then check `rille help` and `moon test --help`.
3. Source [`scripts/rille-run.sh`](scripts/rille-run.sh) and choose the mode once: `RILLE_MODE=wasm` with absolute `RILLE_WASM` and `RILLE_POLICY_DIR` (policies enforced by `moonrun`), or `RILLE_MODE=native` with absolute `RILLE_EXE` (no policy enforced; only where authorized, and record it). Run every command as `rille_run <class> <arguments>`, where the class is the authority the command needs: `readonly`, `query`, `artifact`, `ledger` or `ledger-module`, one example policy each ([commands](references/commands.md#policies)). Never build a command string or use `eval`. Set `ROOT` to the module root, `T` to the exact target, `P` to module-relative package path, `DB` to a fresh absolute analysis directory and `L` to a different ledger directory, and create both empty before the first command. Never place ledger inside dataset or the inverse. Use one writer per ledger. Preserve baseline bytes.
4. Decide whether a scan is necessary: for one obvious source question, read the function and contract first. For multiple sites/packages or missing scope information, execute P01. Do not use a scan as a substitute for the source.
5. Capture baseline test command, exit status and actual failures before editing. A failing baseline does not establish a new regression. If tests cannot run, use a source proof only for claims it actually settles; mark execution NOT_RUN and do not claim verified behavior.

## 2. QUICK REFERENCE — select by task, not by rule count

| Symptom / assigned task | Required procedure | Structural lead (not proof) |
| --- | --- | --- |
| Ad hoc special case, duplicate condition, extra guard, repeated evaluation | [P10](references/procedures/P10-branch-elimination.md) | repeated_condition_text, deep_nesting, similar_branch_shape |
| Extract invariant, prove redundant bound, hoist/cache expression | [P20](references/procedures/P20-invariants.md) | repeated_condition_text, similar_loop_shape, deep_nesting |
| Extract helper, consolidate branch bodies | [P30](references/procedures/P30-function-extraction.md) | similar_branch_shape, similar_loop_shape |
| Design a reusable abstraction, repeated protocols or dispatch | [P40](references/procedures/P40-abstraction.md) | similar_branch_shape, similar_loop_shape, decision_density |
| Flatten nested if/match/guard or remove impossible branch | [P50](references/procedures/P50-nesting.md) | deep_nesting, repeated_condition_text, decision_density |
| Fuse loops / remove a pass | [P60](references/procedures/P60-loops.md) | similar_loop_shape |
| Wrong result, crash, regression, performance claim | [P70](references/procedures/P70-regression.md) | source-first; any rule may supply a lead |
| Design the smallest distinguishing experiment | [P02](references/procedures/P02-probes.md) | mandatory for unresolved behavioral claims |

If several symptoms apply, select the one whose proposed change is smallest. Do not mix unrelated rewrites in one patch. For example, prove a redundant bound before redesigning the whole dispatch. For abstraction design, perform P30 for the smallest viable private helper before proposing a public abstraction.

## 3. Common execution gates

Read [P01 investigation and recovery](references/procedures/P01-investigation.md) before running a scoped audit. Every procedure uses the same gates. They form a closed state machine: the allowed transitions, the terminal dispositions (`accepted`, `rejected`, `deferred`, `supported_not_applied`, `blocked`) and the record each gate writes are in [gates](references/gates.md); a transition not listed there is not allowed.

- **G0 Identity:** pinned tool, source, target, scope and baseline recorded. Unavailable -> `blocked`.
- **G1 Locate:** exact sites, source, complete relevant path/interval, contract and coverage limits recorded. No exact site after P01 §B -> `deferred`.
- **G2 Hypothesis:** state ONE falsifiable claim and a concrete before/after rewrite; list obligations. Run `obligations` only for a supported kind and rule. Unsupported kind -> manual checklist, not invented CLI. No falsifiable claim -> `deferred`.
- **G3 Distinguish:** design P02 probe or adequate source proof. Try the strongest counterexample first. Record expected/observed independently. Counterexample -> `rejected`, or back to G2 once with a narrowed domain that excludes the witness. Unknown required obligation -> `deferred`, not approval. Non-discriminating probe -> repair it and stay in G3. Resolved and patch authorized -> G4; resolved and no patch authorized -> `supported_not_applied`.
- **G4 Experimental patch:** the rewrite itself, made only here: one minimal transformation, retaining the original behavior oracle and negative controls. Do not require the machine plan to become `obligations_met`; it describes the original dataset, not the patch. Needs an unauthorized change -> `supported_not_applied`.
- **G5 Acceptance:** compare baseline and patch return, post-state, effects/order/count when observable, exits/errors and target behavior; run applicable regression suite. Benchmark only if claiming benefit. All equal and no required obligation unresolved -> `accepted`; a difference -> `rejected` (revert) or G2 once narrowed; an unresolved required obligation -> `deferred` (patch not kept). A passing probe is finite evidence, not a universal proof.
- **G6 Record:** preserve evidence, claims and disposition; rescan with a fresh DB if source changes; compare by exact declaration/source mapping, not ID or candidate count alone. Report remaining queue and entry accounting separately from behavior coverage.

## 4. Hard stops and recovery

Each action ends in a transition of [gates](references/gates.md); the disposition it leads to is named.

| Condition | Action |
| --- | --- |
| Stale cursor or selector | Re-read current inventory/metadata for the same snapshot/target. Never fabricate or edit a cursor. |
| Ambiguous declaration | Select exact framed declaration selector; never pick the first display-name match. |
| Budget too small | Reduce page limit or graph nodes, narrow scope; if one record still cannot fit, use direct source or raise budget only within authorization. Never silently truncate JSON. |
| Discovery/entry incomplete | Page failures, recover exact declaration on same snapshot and target (P01 §B); if impossible record the gap: G1 -> `deferred`. A declaration whose `#cfg` excludes the target is not an entry; record it as such, not as a failure. |
| Unknown call, alias, mutation, control transfer, unmodeled arithmetic | Read the contract/source and design a probe (stay in G3); if the obligation stays unknown, G3 -> `deferred`. Do not infer purity or equality. |
| Refuted necessary obligation | G3 or G5 -> `rejected`, with the witness; a different rewrite is a separate proposal from G2. |
| Probe does not distinguish old and faulty alternative | Repair the probe and stay in G3; do not accept its pass. |
| Baseline/patch target mismatch | Invalid comparison: stay in G5 and rerun on the matched target; if it cannot run, record that target NOT_RUN and G5 -> `deferred` (the patch is not accepted). |
| Unauthorized change required | Report the limitation and do not edit: G4 -> `supported_not_applied`, or G0 -> `blocked` when even the investigation is unauthorized. |

## 5. Output contract

Use the checklist and record forms in [P01](references/procedures/P01-investigation.md) and [P02](references/procedures/P02-probes.md). Report source snapshot, targets, exact sites, claim, proposal, obligations and their independent evidence, probe and baseline/patch outcomes, limitations, disposition, and verified vs unmeasured benefit. Keep `agent_submitted` decisions separate from analyzer judgments. Stop on an externally enforced budget or actual queue exhaustion; deferred work is not proven harmless.

Reference documents, loaded when a procedure needs them: [commands](references/commands.md), [evidence](references/evidence.md), [transformations](references/transformations.md) (the seven rewrite kinds and their rows), [claims](references/claims.md), [coverage](references/coverage.md), [troubleshooting](references/troubleshooting.md), [triage](references/triage.md), [verification](references/verification.md), [workflow](references/workflow.md) (scope recipes routed to these procedures) and [negative examples](references/negative-examples.md). They state facts and schemas; the procedures above decide what to do, and where wording differs the procedure governs. Executed probe fixtures for P10–P70: [`examples/procedures`](examples/procedures/README.md); a worked gate trace per procedure, each with a reject or defer branch: [`examples/traces.md`](examples/traces.md); a ledger transcript: [`examples/ledger-session.md`](examples/ledger-session.md).
