# Claims, evidence and decisions in the ledger

The ledger is a second artifact next to the dataset. It never edits the
dataset, never promotes an analyzer judgment, and never overwrites an earlier
decision.

## Lifecycle

```text
annotate  ->  claim  ->  record (evidence)  ->  decide
```

- `annotate`: `unexamined | investigating | deferred | examined`. Deferring
  needs a note with the reason. An absent annotation means `unexamined`.
- `claim`: one atomic, falsifiable sentence with at least one exact source
  location, its assumptions, its target restrictions and what would change
  your mind. `candidate_ids` may be empty for a claim you found in the source
  yourself; the location is still required and must be a source input of the
  same dataset.
- `record`: evidence with an explicit method
  (`source_read | contract | compile_check | differential_test | benchmark |
  analyzer_fact | proof`), a statement, optional artifacts and limitations, and
  an optional counterexample. Only `analyzer_fact` may cite analyzer evidence
  ids, and it must cite them.
- `decide`: `judgment` (`unknown | proven | refuted`) plus `disposition`
  (`unresolved | actionable | no_change | needs_benchmark | needs_contract`), the
  supporting evidence ids, a reason and an explicit reviewer. A `refuted`
  decision must rest on a counterexample or a contradicting source/contract,
  not on the absence of evidence.

## What the judgments mean

| Field | Question | Who can answer |
| --- | --- | --- |
| analyzer `proven` | proven under the recorded model and assumptions | the analyzer, for its own proposition only |
| claim `proven` | reviewed as supported under the claim's assumptions | the reviewer |
| claim `refuted` | contradicted by concrete evidence | the reviewer |
| `disposition` | what to do next | the reviewer |
| transformation correctness | is this specific rewrite correct | a named patch verifier, never a claim |

## Replay rules you can rely on

- Events are ordered files named by sequence; each carries the previous event
  id and a SHA-256 over its canonical fields.
- A missing sequence, a tampered field, an unknown event type, a duplicate
  claim or evidence id, or an unknown reference stops replay. The ledger is not
  repaired automatically.
- The latest decision by sequence is effective; earlier ones stay in the chain.
- A cursor from before an append is stale, and the query says so.
- `rille ledger validate --db <db> --ledger <ledger>` checks the dataset and
  source-snapshot identity, candidate and analyzer-evidence references, source
  locations against the stored input manifest, artifact digests and the
  refutation rule. It cannot decide whether the natural-language proposition is
  true.
