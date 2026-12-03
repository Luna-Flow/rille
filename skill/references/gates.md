# Gates G0–G6: the state machine

Every proposal investigated under P10–P70 moves through the gates below. A
proposal is one falsifiable claim with one concrete rewrite (G2); a second
rewrite of the same code is a second proposal with its own run. The machine
has seven working states and five terminal dispositions. A transition that is
not in the table is not allowed.

## States

| State | Meaning |
| --- | --- |
| G0 Identity | tool build, source revision, target, scope and baseline being pinned |
| G1 Locate | exact sites, source, contract and coverage limits being established |
| G2 Hypothesis | one falsifiable claim, one concrete before/after rewrite, its obligations |
| G3 Distinguish | the claim being tested by a probe (P02) or a source proof |
| G4 Patch | one minimal experimental change being made, with the original oracle and negative controls kept |
| G5 Acceptance | baseline and patch being compared on every observable the claim covers |
| G6 Record | the disposition, evidence and remaining queue being written |

Terminal dispositions, each written at G6:

| Disposition | Meaning |
| --- | --- |
| `accepted` | the patch passed G5; every required obligation is resolved by named evidence |
| `rejected` | a witness refutes the claim or a required obligation; the witness is kept |
| `deferred` | a required result is unknown and the missing evidence is named |
| `supported_not_applied` | the claim passed G3, and no patch was authorized (audit mode) or none is needed (a finding about a property, not a rewrite) |
| `blocked` | G0 cannot be completed: the right tool, source, target or authorization is unavailable |

## Transitions

| From | Condition (evaluated on the gate's record) | To |
| --- | --- | --- |
| start | a proposal or an investigation is assigned | G0 |
| G0 | tool, revision, target, scope and baseline recorded | G1 |
| G0 | any of them unavailable, or the right executable cannot be identified | G6 `blocked` |
| G1 | at least one exact site, its source and contract read, coverage limits recorded | G2 |
| G1 | no exact site after P01 §B recovery on the same snapshot and target | G6 `deferred` |
| G2 | one falsifiable claim, the rewrite, and its obligation list written | G3 |
| G2 | no falsifiable claim can be stated from what G1 found | G6 `deferred` |
| G3 | a counterexample to the claim as stated | G6 `rejected`, or G2 once with a narrowed claim (below) |
| G3 | every obligation the claim needs is resolved by a discriminating probe or a source proof, and patching is authorized | G4 |
| G3 | the same, and patching is not authorized or not part of the claim | G6 `supported_not_applied` |
| G3 | a required obligation stays unknown after the probe or proof | G6 `deferred` |
| G3 | the probe does not discriminate the claim from its faulty alternative | G3 (repair the probe; P02) |
| G4 | the minimal patch is made; the oracle and negative controls are kept | G5 |
| G4 | the patch cannot be made without an unauthorized change (public API, contract, target, dependency, workload) | G6 `supported_not_applied` |
| G5 | baseline and patch agree on every compared observable, the regression suite passes, no required obligation is unresolved | G6 `accepted` |
| G5 | any compared observable differs, or the regression suite fails | G6 `rejected` (the patch is reverted), or G2 once with a narrowed claim |
| G5 | baseline and patch were not run on the same target, build mode or inputs | G5 (rerun matched) |
| G5 | a required target cannot be run matched: it is NOT_RUN | G6 `deferred` (the patch is not kept) |
| G5 | a required obligation turns out unresolved | G6 `deferred` (the patch is not kept) |
| G6 | every dataset the record cites passes `validate` | end, with the disposition |
| G6 | a cited dataset fails `validate` | G1 (the evidence drawn from it is void: rebuild the dataset and redo the gates that used it) |

No other transition exists. In particular: G2 never goes to G4 (a patch is
never made before the claim is distinguished), G3 never goes to G5, and no
state reaches `accepted` except through G5. Removing or rewriting code is the
G4 action itself; nothing is removed "after G5".

**Narrowing.** A counterexample at G3 or G5 may send the proposal back to G2
once, with a claim whose domain excludes the witness and which is still
useful. The record keeps the old claim, the witness and the new domain. A
narrowed claim that fails again goes to `rejected`; it is not narrowed a
second time in the same run.

**Rescan.** After an accepted patch changes source, G6 rescans into a fresh
dataset and compares by exact declaration and source mapping, never by
candidate id or count.

## The record each gate writes

Every gate writes one record with these fields. `next` must be a target of
the transition table for the gate's `result`.

| Field | Content |
| --- | --- |
| `gate` | G0 … G6 |
| `input` | what the gate starts from (the previous record, the source, the dataset) |
| `action` | the exact command, read or probe, as run |
| `expected` | what the gate needs to see, stated before the action |
| `observed` | what was seen: output excerpt, exit status, probe result, with its location |
| `result` | `pass` or `fail`, by the pass and fail conditions below |
| `next` | the next state or terminal disposition |
| `evidence` | the files, logs, ledger events or fixture tests that hold `observed` |

Mandatory actions and their conditions:

| Gate | Input | Action | Expected output | Pass if | Fail if | Next on pass / fail | Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G0 | the task | record task, mode, target, revision and dirty state; `rille_run readonly help`; baseline test command and its result | help lists `obligations`, `coverage`, `ledger`; a baseline status | every item recorded; the executable is the pinned build | the build or revision cannot be identified, or the baseline cannot be run and no source-only scope is authorized | G1 / `blocked` | help output, `git` revision, baseline log |
| G1 | G0 record | P01 §A (inventory, scan, coverage; `validate` now or deferred per P01 step 3) or a direct source read for one site; read the contract | exact site keys, source spans, `complete_claim`, failed/partial entries | the site is exact and its entry complete, or its gap is recorded | no exact site after P01 §B | G2 / `deferred` | scan summary, coverage pages, source excerpt |
| G2 | G1 record | write the claim, the before/after rewrite, the obligations; `rille_run query obligations` for a supported kind and rule | one claim that one input could refute; an obligation list | the claim, rewrite and obligations are written | no falsifiable claim | G3 / `deferred` | the claim text (ledger `claim` event when a ledger is used), the plan |
| G3 | G2 record | P02 probe (with its faulty alternative) or a source proof, strongest counterexample first | the expected value of each probe, written before running it | each required obligation resolved and the probe discriminates | a counterexample; an unresolved required obligation; a non-discriminating probe | G4 or `supported_not_applied` / `rejected`, G2, `deferred` or G3 | probe source and log, the proof text, ledger `record` events |
| G4 | G3 record | the one minimal change in an authorized location | the change compiles; the oracle and controls are unchanged | the patch exists and nothing else changed | an unauthorized change would be needed | G5 / `supported_not_applied` | the diff |
| G5 | G4 record | run the oracle, the controls and the regression suite on baseline and patch, on every required target | equal observables; suite passes | all compared observables equal; no obligation unresolved | any difference, a suite failure, or an unresolved obligation | `accepted` / `rejected`, G2 or `deferred` | test logs for both trees |
| G6 | the last record | `rille_run query validate` on every dataset the record cites, unless already validated (P01 step 3); write the disposition, the evidence list and the remaining queue; rescan after a source change | `ok: true` for each cited dataset; a disposition from the terminal list | validated and written | a cited dataset fails validation | end / G1 | `validate` output, ledger `decide`/`annotate` events, the report |

A gate's record is written even when its result is `fail`: a rejected or
deferred proposal is a result, not a gap. Worked traces of every procedure,
each with a reject or defer branch, are in
[`../examples/traces.md`](../examples/traces.md).
