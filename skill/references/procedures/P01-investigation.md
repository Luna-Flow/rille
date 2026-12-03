# P01 — Scope, queue, evidence and recovery

**Entry:** P00 complete; more than one site or exact scope not already established. **Exit:** a bounded queue, exact locations, known coverage limitations and one atomic claim per investigated proposal. Commands below require the pinned v0.0.5 implementation, not published v0.0.4. Every command goes through `rille_run <class>` set up in P00 ([`scripts/rille-run.sh`](../../scripts/rille-run.sh)); the class names the policy it runs under (`commands.md`, "Running the pinned build"). Variables denote real values, never literal placeholders.

## A. Normal checklist

1. `rille_run readonly inventory --module "$ROOT" --target "$T" --package "$P" --format summary` (omit package for module-wide scope). Save output. Check exclusions, diagnostics and discovery/accounting. Use full inventory only if exact declaration details are required; full inventory does not accept scoped `--package`.
2. `rille_run artifact scan --module "$ROOT" --target "$T" --package "$P" --profile evidence --findings selected --out "$DB" --format summary`. Substitute a real `--file` or exact `--declaration-id` when needed. Use fresh DB; `--format summary` requires `--out`. Save stdout and status. Do not substitute `reachable` for `selected` without recording changed scope.
3. Full validation, `rille_run query validate --db "$DB"`. When: (a) immediately for a dataset this run did not produce (untrusted: another session, another tool, a copied directory) or one resumed from an earlier session; (b) for a fresh controlled dataset (scanned by this run with `rille_run artifact scan --out` into a directory created empty for it, with no other writer) it may be deferred until before any G6 record, report or acceptance that cites it, and before the dataset is handed to anyone else. Queries may run first because each verifies every file it reads against the manifest and refuses a corrupt one (exit 4); a file no query read is checked only by `validate`. A fresh dataset that ends up cited by nothing (an exploratory scan) needs no full validation; record it as unused. Any query that reports a corrupt artifact or invalid dataset -> validate now. Nonzero -> stop using DB; diagnose and rebuild into another DB. Exit 0 is internal consistency, not semantic truth. Measured cost and the corruption check: `evaluation/release-0.0.5/v0.0.5/logs/validation-deferral/`.
4. `rille_run query coverage --db "$DB" --limit 10 --max-output-bytes 12000`. Read `complete_claim` and `records_match_selection`, not just `invariant_ok`. For each of partial, failed, not_run, page `rille_run query coverage --db "$DB" --status "$S" --limit 10 --max-output-bytes 12000`; append returned `--cursor` unchanged until absent. Use `--group-by package|reason|declaration-kind|status` separately for aggregate questions (one actual dimension per call). Group cursors and entry cursors are not interchangeable. If budget refuses one item, follow P00 recovery. Discovery failures/declaration gaps are not the same thing as selected failed entries. Keep their counts and inspect source input diagnostics where necessary.
5. `rille_run query findings --db "$DB" --group-by rule --max-output-bytes 12000` (no limit/cursor/evidence for this grouping). If budget fails, use compact pagination. Establish queue by rule and package, not by arbitrary candidate quota. `rille_run query findings --db "$DB" --format compact --limit 10 --max-output-bytes 12000`; follow cursor unchanged with same filters and evidence mode. When filtering, use the exact returned rule ID (e.g. `structural/repeated_condition_text`). Do not invent a prefix or strip it.
6. For selected candidate ID `C`, `rille_run query inspect --db "$DB" --id "$C" --view summary --max-output-bytes 12000`. Read all relevant sites; summary/compact first_site is only a locator, not every occurrence. If direct source and contract settle the question, skip evidence/graph queries. Otherwise `rille_run query inspect --db "$DB" --id "$C" --view evidence --max-output-bytes 48000`. If it does not fit, use bounded compact summaries or direct source; never claim omitted propositions are absent. `findings --format compact --with-evidence` fetches evidence for the returned/attempted page; it is not an arbitrary ID filter. Batch inspect only known IDs, repeat `--id` for each, at most 32. Choose `--view graph --max-nodes 40 --max-output-bytes 16000` only if local control structure is needed; graph excerpt is not whole control flow.
7. Read source including actual leaf operations, arguments, bindings, writes, calls and exits, not only conditions. Read relevant tests/contracts. Identify the exact interval or body affected by the proposed change.
8. If using ledger: `rille_run ledger ledger init --db "$DB" --out "$L"`; on restart validate and query existing ledger instead of reinitializing. `rille_run ledger ledger annotate --db "$DB" --ledger "$L" --id "$C" --state investigating --note 'exact question under investigation'`. Record atomic claims/evidence/decisions using existing schema (`references/claims.md`, `examples/ledger-session.md`); keep ledger artifact paths permitted and digest verified. Mark `examined` only after a real investigation; mark `deferred` with exact missing evidence. `rille_run ledger ledger query --db "$DB" --ledger "$L" --state unexamined --limit 10 --max-output-bytes 12000`. Source-only claims have no candidate state. Use `rille_run ledger-module ledger validate --db "$DB" --ledger "$L" --module "$ROOT"` only when the task permits reading the original source; otherwise coordinate shape/path only. Do not claim source bounds verified when false.

## B. Failed-entry recovery

- Preserve first failure and diagnostic. From a coverage entry copy exact `selector` (not display name) into `scan --module "$ROOT" --target "$T" --declaration-id "$SELECTOR" --profile evidence --out "$RETRY_DB" --format summary` with a fresh path. A different source snapshot/target invalidates selector; regenerate from current inventory only if a different experiment is intended.
- If failure persists, inspect actual source and parser/target config. Do not switch targets silently. Record NOT_RUN / partial / failed exactly. Do not count a source-only examination as a successful Rille entry.
- Do not declare complete module discovery from complete selected entries. Keep exclusions separate. Do not equate file read, branch coverage, and property coverage.

## C. Queue policy

Prioritize user-requested risks first, then concrete potential correctness defects, then repeated expensive/complex operations, then maintainability. Within ties use stable rule/site order. Sample across families before spending the rest of the budget; refuting three similar candidates changes priority, not the status of all others. Revisit distinct arguments, bindings, effects and edge cases. Stop only when actual queue empty, all remaining explicitly deferred, or external budget/blocker reached. Report count of unexamined candidates even if stopped. Do not use a hard 10–20-candidate cap as saturation.

## D. Claim/proposal record (fill every field)

```text
identity: tool revision/version; source snapshot/revision; target; scope
site(s): exact declaration, file/span, site ID, candidate ID if applicable
procedure: Pxx
contract: exact source/doc/test reference; allowed input domain; unknowns
claim: one falsifiable sentence; expected property; what refutes it
proposal: original interval -> proposed interval; no patch yet / isolated patch
machine evidence: proposition, raw/effective judgment, admission, subject, model
obligations: one per row; independently established / refuted / unresolved; oracle
probe: input, pre-state, expected, observed, target, command, exit, artifact
controls: positive path; boundary; faulty alternative; negative case
patch verification: baseline vs patch; post-state/effect trace; suite results
benefit: exact structural metric / paired measured metric / unmeasured
status: unresolved / actionable / no_change / needs_contract / needs_benchmark
limitations: remaining queue, unexamined sites, failed/partial entries, NOT_RUN
```

A ledger decision is a reviewed claim (`agent_submitted`), not a transformation certificate. For a raw historical proof use inconclusive evidence, never Supports/Contradicts merely because its raw judgment says proven/refuted. Use a source-only claim if the tool did not identify the site; absence of a structural candidate is not a veto.

Gate transitions and the record each gate writes: [gates](../gates.md). Worked trace with its reject or defer branch: [P01 trace](../../examples/traces.md#p01).
