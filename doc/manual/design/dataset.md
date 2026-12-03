# Analysis dataset: design

## Schema

The dataset is `rille.analysis/2`:

```text
analysis/
  manifest.json
  inventory.jsonl
  entries.jsonl
  candidates.jsonl
  diagnostics.jsonl
  statistics.json
  evidence/<candidate-digest>.jsonl
  graphs/<entry-digest>.json
```

`rille.graph/1` documents are stored unchanged under `graphs/`; the
manifest records compatibility with `rille.graph/1` and `rille.audit/1`.

## Structured identity

- **Source snapshot**: module, target, module commit (known or unknown with a
  reason), and a digest over every selected file's path and content digest.
- **Entry**: package identity, display name and depth.
- **Site**: defining package, function name and the edge path inside the
  function. No delimiter-joined string is parsed back into identity.
- **Occurrence**: entry, graph-local node id, site and span. Node ids are
  graph-local and are never treated as global identity.
- **Candidate**: snapshot plus a digest of the rule id, rule version, exact
  site list and proposition summary.
- **Evidence**: candidate plus a digest of the proposition, judgment and
  details.

Candidate ids are deterministic within one snapshot. Equal ids therefore
mean the same rule, same sites and same proposition in the same source
content. Cross-revision correspondence is never inferred from equal display
text; it must be established explicitly and remains uncertain otherwise.

## Deduplication

Cross-entry structural deduplication keys on the structured rule/site/
summary identity and preserves every occurrence. A contextual semantic claim
is not merged merely because it points at the same source site: evidence
identity includes the proposition and judgment.

## Judgments

A judgment is `proven` (with its verification), `refuted` (with a
counterexample or a reason) or `unknown` (with a reason). There is no
numeric confidence. `correctness` and `benefit` are separate: a candidate can
be correct and not worth rewriting, or beneficial-looking and unproven.

## Queries and cursors

`findings` filters by rule, package and file, sorts by the candidate's stable
sort key and id, and applies `--limit`. The response always reports total,
returned, offset, limit and truncation. A cursor is
`v1:<snapshot>:<filter-digest>:<offset>`; a different snapshot or filter set
is a stale cursor and an error. `inspect` returns one candidate, its evidence
records, or a breadth-first local graph excerpt rooted at an occurrence,
bounded by `--max-nodes`. Byte truncation drops records, sets `truncated`
and `omitted_for_bytes`, and never emits invalid JSON.

## Writing

Writing is an executable-boundary operation and requires an explicit
`--out <dir>` and a WASM policy that allows writing that directory. Without
`--out`, every command is stdout-only.
