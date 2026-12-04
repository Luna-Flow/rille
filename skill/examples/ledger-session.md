# A ledger session, command by command

Every command below was run on the procedure fixtures
(`skill/examples/procedures`, package `p10`) with a v0.0.5 build of this
repository made before its release: the wasm build under `moonrun --policy`, one policy per
operation (`references/commands.md`). The full commands, outputs and exit
statuses are kept in
`evaluation/release-0.0.5/v0.0.5/logs/skill/` (steps 30–99); the outputs
below are excerpts of those logs, not reconstructions. The logs call
`moonrun --policy <class>.json rille.wasm` directly; `rille_run <class>` in
wasm mode runs exactly that command, and is how the commands are written
here. `$DB`, `$L` and `$IN` are absolute paths; the dataset and ledger
directories were created empty first, because `moonrun` resolves every policy
root when it starts.

```bash
. /abs/skill/scripts/rille-run.sh
RILLE_MODE=wasm
RILLE_WASM=/abs/rille/_build/wasm/release/build/cmd/rille/rille.wasm
RILLE_POLICY_DIR=/abs/policy   # artifact.json query.json ledger.json ledger-module.json
```

## 1. Persist a dataset with a bounded reply

```bash
rille_run artifact scan --module "$MOD" --target native --profile evidence \
  --findings selected --out "$DB" --format summary
```

`rille.scan-summary/1`, 2,256 bytes: 38 entries, all complete,
`complete_claim: complete_known_scope`, 11 candidates.

## 2. Pick the candidates from the compact page

```bash
rille_run query findings --db "$DB" --format compact --with-evidence \
  --rule structural/repeated_condition_text --limit 10 --max-output-bytes 48000
```

Two of the four candidates are the P10 pair. For `twice_mutable` the summary
lists, among its three excerpts:

```json
{"proposition":"predicate_equivalence","judgment":"unknown",
 "effective_judgment":"unknown","admission":"rejected_semantic_evidence",
 "admission_reason":"no_model","necessary":true,
 "reason":"at least one condition is outside the finitely supported Boolean subset or unresolved: ..."}
{"proposition":"same_reaching_definition","judgment":"refuted",
 "effective_judgment":"refuted","admission":"structural_observation",
 "reason":"a referenced binding has a different reaching definition"}
```

`ready` is a mutable local, so the condition is outside the finite model of
immutable Bool parameters; for `twice_immutable` the same proposition is
`proven` as `current_semantic_evidence` (step 39 of the logs).

## 3. A claim refuted by a witness

```bash
rille_run ledger ledger init --db "$DB" --out "$L"
rille_run ledger ledger annotate --db "$DB" --ledger "$L" --id "$CM" --state investigating \
  --note "does the second ready && enabled test see the value the first saw?"
rille_run ledger ledger claim  --db "$DB" --ledger "$L" --input "$IN/claim-mutable.json"
rille_run ledger ledger record --db "$DB" --ledger "$L" --input "$IN/ev-mutable-witness.json"
rille_run ledger ledger record --db "$DB" --ledger "$L" --input "$IN/ev-mutable-rd.json"
rille_run ledger ledger decide --db "$DB" --ledger "$L" --input "$IN/decide-mutable.json"
rille_run ledger ledger annotate --db "$DB" --ledger "$L" --id "$CM" --state examined \
  --note "refuted by the (true, true) witness; see claim-mutable-merge"
```

The claim is the proposal, stated so that one input can refute it. Every
array is required, even when empty.

```json
{"claim_id":"claim-mutable-merge","candidate_ids":["<CM>"],
 "root_cause_key":"p10.twice_mutable.ready","kind":"correctness",
 "proposition":"merging the two ready && enabled tests of twice_mutable into one test preserves its result and trace",
 "locations":[{"file":"src/p10/p10.mbt","start":[36,3],"end":[44,4]}],
 "assumptions":["the merge is p10::merged: one test, both bodies in order"],
 "target_restrictions":[],"contract_refs":[],
 "would_change_my_mind":"a valuation of (ready0, enabled) on which twice_mutable and merged differ",
 "proposed_remedy":null}
```

The deciding record is a differential test with a structured witness. Its
artifact is the fixture test log, copied under the ledger's `artifacts/` and
cited by its SHA-256; the source reference is the assignment that makes the
values differ (`ready = false`, line 39).

```json
{"claim_id":"claim-mutable-merge","evidence_id":"ev-mutable-witness",
 "method":"differential_test","relation":"contradicts",
 "statement":"on ready0 = true, enabled = true twice_mutable returns 1 with trace [a] and merged returns 3 with trace [a, b]",
 "artifact_refs":[{"path":"artifacts/p10-test-native.txt","sha256":"<sha256>"}],
 "analyzer_evidence_ids":[],
 "source_refs":[{"file":"src/p10/p10.mbt","start":[39,5],"end":[39,18]}],
 "limitations":["one valuation; the claim is universal, so one witness refutes it"],
 "counterexample":{"input":{"ready0":true,"enabled":true},
   "expected":{"result":1,"trace":["a"]},"observed":{"result":3,"trace":["a","b"]},
   "target":"native","assumptions":["merged is the proposed merge"]}}
```

The analyzer's refuted reaching definition is cited, but as `inconclusive`:
a different reaching definition is not a different runtime value, so it does
not by itself refute the merge.

```json
{"claim_id":"claim-mutable-merge","evidence_id":"ev-mutable-reaching-definition",
 "method":"analyzer_fact","relation":"inconclusive",
 "statement":"the analyzer refutes same_reaching_definition for the two tests: ready has another reaching definition at the second test",
 "artifact_refs":[],"analyzer_evidence_ids":["<same_reaching_definition record>"],
 "source_refs":[],
 "limitations":["a different reaching definition is not a different runtime value; it does not by itself refute the merge"],
 "counterexample":null}
```

```json
{"claim_id":"claim-mutable-merge","judgment":"refuted","disposition":"no_change",
 "evidence_ids":["ev-mutable-witness","ev-mutable-reaching-definition"],
 "reason":"the first branch assigns ready = false, so on (true, true) the merge runs the second body and the original does not",
 "reviewer":"maintainer"}
```

## 4. An upgrade the ledger refuses

Citing the mutable candidate's `predicate_equivalence` record as `supports`
is refused (exit 4) and appends nothing:

```text
rille: the ledger does not validate: the evidence ev-mutable-predicate-upgrade
supports its claim by citing analyzer evidence ev-08c3fa6e…, which is not
admissible (rejected_semantic_evidence: no_model); its machine judgment is
unknown and its effective judgment unknown
```

An `analyzer_fact` may support or contradict only through an admissible
record's effective judgment (`references/claims.md`).

## 5. A claim supported on a finite domain

For `twice_immutable` the claim covers every valuation of its two Bool
parameters. Two `supports` records: the analyzer's `predicate_equivalence`
(proven, `current_semantic_evidence`, limited to equal predicates) and the
exhaustive four-row test of the fixture for result and trace. The decision is
`proven` with disposition `actionable`; it is a reviewed claim
(`provenance: agent_submitted`), not a certificate of the rewrite, and the
`obligations` plan for the same candidate stays `incomplete` (step 42 of the
logs: only `predicate_equivalence` is proven there).

A third candidate, the deep nesting in `p20::count_guarded`, is annotated
`deferred` with the missing evidence named in its note.

## 6. Validate, resume, and check the dataset was not written

```bash
rille_run ledger ledger validate --db "$DB" --ledger "$L"
rille_run ledger-module ledger validate --db "$DB" --ledger "$L" --module "$MOD"
rille_run ledger ledger query --db "$DB" --ledger "$L" --state unexamined --limit 10 --max-output-bytes 12000
```

```json
{"schema":"rille.ledger-validate/1","events":12,"source_bounds_verified":false,
 "source_reference_validation":"manifest_paths_and_coordinate_shape_only","ok":true,"errors":[]}
{"schema":"rille.ledger-validate/1","events":12,"source_bounds_verified":true,
 "source_reference_validation":"source_text_bounds_against_stored_digests","ok":true,"errors":[]}
```

Only `--module` checks line and column bounds against the source text;
without it a location is checked for its manifest path and coordinate shape
only, so cite coordinates you read from the file. The unexamined query returns the 8 candidates
without an annotation; the three annotated ones and their claims carry over
from the events. A SHA-256 over every file of the dataset directory is the
same before `ledger init` and after the last `ledger validate`.

## Anti-patterns this session avoids

- Reading the whole manifest or every graph to learn one line.
- Citing a rejected or historical record as support, or a reaching-definition
  record as proof about runtime values.
- Treating `obligations_met`, `incomplete` or a reviewed `proven` claim as a
  transformation certificate.
- Editing the dataset to record a decision.
