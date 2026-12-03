# A ledger session, command by command

Every command below was run against the checked-in fixture
`testdata/acceptance/repo` (package `semantics`) with the v0.0.5 working tree.
The outputs are excerpts, not reconstructions.

## 1. Persist a dataset with a bounded reply

```bash
rille scan --module testdata/acceptance/repo --package semantics \
  --profile evidence --out scratch/db --format summary
```

```json
{"schema":"rille.scan-summary/1","out":"scratch/db",
 "dataset":"dataset-daa744ce6d8f33d1…","profile":"evidence",
 "statistics":{"entries_total":8,"entries_complete":8,"deduplicated_candidates":3},
 "diagnostic_counts":{"parser":1,"missing_package":1},"manifest_path":"manifest.json"}
```

1,151 bytes. The same scope with the default format prints 15,908 bytes,
11,283 of them the manifest.

## 2. Pick a candidate without inspecting it

```bash
rille findings --db scratch/db --format compact --limit 1
```

```json
{"schema":"rille.findings/2","total":3,"returned":1,"truncated":true,
 "next_cursor":"v2:dataset-daa744ce…:compact:0:1",
 "candidates":[{"id":"cand-98432c18…","rule":"structural/repeated_condition_text",
   "first_site":{"file":"src/semantics/semantics.mbt","start":[13,3],
                 "end":[15,4],"site":"semantics::changed_state#body0"},
   "distinct_site_count":2,"occurrence_count":2,
   "packages":["Test/acceptance/semantics"],
   "files":["src/semantics/semantics.mbt"],"evidence_count":9,
   "obligation_status":{"judgment":"unknown","reason":"no transformation was specified: the records are atomic observations, not an obligation contract"},
   "transformation_correctness":{"judgment":"unknown","reason":"no transformation was specified"},
   "evidence_summary":null,"next_action":"inspect_evidence"}]}
```

The line `src/semantics/semantics.mbt:13` needed no `inspect`.

## 3. Record the investigation, then resume it

```bash
rille ledger init --db scratch/db --out scratch/ledger
rille ledger annotate --db scratch/db --ledger scratch/ledger \
  --id cand-98432c18… --state investigating --note "read both spans"
rille ledger claim --db scratch/db --ledger scratch/ledger --input claim.json
rille ledger record --db scratch/db --ledger scratch/ledger --input evidence.json
rille ledger decide --db scratch/db --ledger scratch/ledger --input decision.json
```

`claim.json` (every array is required, even when empty; a missing or `null`
array is refused):

```json
{"claim_id":"claim-001","candidate_ids":["cand-98432c18…"],
 "root_cause_key":"semantics.changed_state.current",
 "kind":"correctness",
 "proposition":"the second `current > threshold` test reads a different value of `current` than the first",
 "locations":[{"file":"src/semantics/semantics.mbt","start":[13,3],"end":[15,4]}],
 "assumptions":[],"target_restrictions":[],"contract_refs":[],
 "would_change_my_mind":"a proof that both tests always see the same value",
 "proposed_remedy":null}
```

`evidence.json`:

```json
{"claim_id":"claim-001","evidence_id":"ev-source-1",
 "method":"source_read","relation":"contradicts",
 "statement":"the first test assigns `current` before the second test reads it",
 "artifact_refs":[],"analyzer_evidence_ids":[],
 "source_refs":[{"file":"src/semantics/semantics.mbt","start":[13,3],"end":[15,4]}],
 "limitations":[],"counterexample":null}
```

`decision.json`:

```json
{"claim_id":"claim-001","judgment":"refuted","disposition":"no_change",
 "evidence_ids":["ev-source-1"],
 "reason":"the first test assigns `current`",
 "reviewer":"maintainer"}
```

A `contradicts` record needs a structured witness or a source contradiction:
`counterexample: null` is accepted here only because `source_refs` names the
assignment. A `supports` record may not carry a witness, and a decision's
judgment must match the relation of the records it cites.

```bash
rille ledger query --db scratch/db --ledger scratch/ledger --limit 2
rille ledger validate --db scratch/db --ledger scratch/ledger
```

```json
{"schema":"rille.ledger-validate/1","events":4,"ok":true,"errors":[]}
```

## 4. Resume in a new process

```bash
rille ledger query --db scratch/db --ledger scratch/ledger --state unexamined
```

Only the candidates without an annotation are returned; the examined one and
its claim carry over from the events, and the dataset was never written.

## Anti-patterns this session avoids

- Reading the whole manifest or every graph to learn one line.
- Inspecting the same candidate again after a restart.
- Treating `obligation_status: unknown` as permission to rewrite.
- Editing the dataset to record a decision.
