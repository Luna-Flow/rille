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
  analyzer_fact | proof`) and an explicit relation
  (`supports | contradicts | inconclusive`). It needs a statement, at least one
  real reference (`source_refs`, an artifact, a verified analyzer record, or a
  structured witness), and a limitation list. `counterexample` is a required
  key: `null`, or a `{input, expected, observed, target, assumptions}` object
  whose expected and observed values differ. A support may not carry a
  witness; a contradiction needs one, or a source reference. `compile_check`,
  `differential_test` and `benchmark` need an artifact holding the result. Only
  `analyzer_fact` may cite analyzer evidence ids, and it must cite them without
  upgrading their judgment.
- `decide`: `judgment` (`unknown | proven | refuted`) plus `disposition`
  (`unresolved | actionable | no_change | needs_benchmark | needs_contract`), the
  supporting evidence ids, a reason and an explicit reviewer. `proven` needs at
  least one `supports` record; `refuted` needs at least one concrete
  `contradicts` record (a structured witness or a source contradiction), not a
  method label or the absence of evidence; `unknown` may cite inconclusive
  records, or none when the reason states what is missing.

## What the judgments mean

| Field | Question | Who can answer |
| --- | --- | --- |
| analyzer `proven` | proven under the recorded model and assumptions | the analyzer, for its own proposition only |
| evidence `relation` | does this record support, contradict or leave the claim undecided | the submitter |
| claim `proven` | reviewed as supported under the claim's assumptions | the reviewer |
| claim `refuted` | contradicted by a concrete witness or source contradiction | the reviewer |
| `disposition` | what to do next | the reviewer |
| transformation correctness | is this specific rewrite correct | a named patch verifier, never a claim |

A query shows a decision as `reviewed_claim_judgment` with
`provenance: agent_submitted`: it is a review record, never a machine proof.

## Replay rules you can rely on

- Events are ordered files named by sequence; each carries the previous event
  id and a SHA-256 over its canonical fields.
- A missing sequence, a tampered field, an unknown event type, a duplicate
  claim or evidence id, or an unknown reference stops replay. The ledger is not
  repaired automatically.
- The latest decision by sequence is effective; earlier ones stay in the chain.
- A cursor from before an append is stale, and the query says so.
- `rille ledger validate --db <db> --ledger <ledger>` checks the dataset and
  source-snapshot identity, candidate and analyzer-evidence references, every
  annotation ever appended, artifact digests and the refutation rule. Without
  `--module` a source location is checked only for a path the input manifest
  names and a valid coordinate shape (lines and columns start at 1, the end is
  not before the start); the report says `"source_bounds_verified": false`
  and `"source_reference_validation":
  "manifest_paths_and_coordinate_shape_only"`. With `--module <root>` it reads
  `moon.mod` and each cited source file read-only, refuses any whose bytes
  differ from the dataset's stored digest or are not UTF-8, and checks line
  and column bounds (columns count code points; the end is exclusive, so
  `[l, 1]..[l, 1]` is a valid empty range); it then reports
  `"source_text_bounds_against_stored_digests"`. It cannot decide whether the
  natural-language proposition is true.
- An `analyzer_fact` record cites the *effective* machine judgment of an
  *admissible* record: `supports` needs a record whose effective judgment is
  `proven` and `contradicts` one whose effective judgment is `refuted`, and in
  both cases the record must be admitted as current semantic evidence or as a
  structural observation of its own proposition. A historical (withdrawn or
  unrecognized model), rejected or undecided record can be cited only as
  `inconclusive`, whatever its raw judgment says. The cited records are read
  through the same validated reader and the same admission as `obligations`
  (`interpret_evidence`). Matching a judgment does not prove the claim's prose:
  a proven `same_reaching_definition` supports a claim about reaching
  definitions, not one about runtime values.
