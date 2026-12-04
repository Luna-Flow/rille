# Scope recipes

These are the command sequences for the usual scopes. They locate sites and
fill the queue; what to do with a candidate is decided by the procedure the
handbook routes it to (`SKILL.md` §2), and every claim passes gates G0–G6.
Commands go through `rille_run <class>` from P00 (`commands.md`, "Running
the pinned build"), which runs the pinned v0.0.5 build; the published `@0.0.4`
has no `--format summary`, `coverage`, `obligations` or `ledger`.

## Terms to keep apart

| Term | What it is | What it is not |
| --- | --- | --- |
| structural candidate | a rule matched a shape: repeated condition text, deep nesting, decision density, similar branch or loop shape | a defect, or a rewrite proposal |
| evidence record | one proposition with a raw judgment, an admission and an effective judgment (`evidence.md`) | a proof of any other proposition |
| obligation plan | the rows a named rewrite kind needs, judged from admissible records (`transformations.md`) | a certificate: `transformation_correctness` stays `unknown` |
| ledger decision | a reviewed claim, `provenance: agent_submitted` (`claims.md`) | an analyzer judgment |

## One declaration

1. Read the declaration and its contract first. For one obvious question, stop
   here and follow the procedure without a scan (P00 step 4).
2. Find it: `rille_run readonly inventory --module "$ROOT" --target "$T" --package "$P"
   --format summary`, or the full inventory for its `selector`.
3. `rille_run artifact scan --module "$ROOT" --target "$T" --declaration-id "$SELECTOR"
   --profile evidence --out "$DB" --format summary`, then P01 steps 3–7.
4. `rille_run readonly graph --module "$ROOT" --package "$P" --entry <name> --depth 1
   --format text` when the decision structure helps; it is a syntax-derived
   tree, not a CFG.

## One package or file

P01 §A as written, with `--package "$P"` or `--file <path>`. A file scan still
resolves callees from the rest of the module; selection changes what is
reported, never what is resolved.

## A repository

1. `rille_run readonly inventory --module "$ROOT" --target "$T" --format summary`; read
   `complete_claim`, the exclusions and `accounting_violations` (which must be
   empty; `accounting` holds counters and is not expected to be).
2. Choose the scope explicitly (packages, files or declarations) instead of
   every entry, and record the choice.
3. P01 §A steps 2–8 on that scope, then §B for each failed or partial entry
   and §C for the queue.
4. Report coverage as `coverage.md` says; never claim complete coverage while
   an entry is `partial`, `failed` or `not_run`.

## Changing code

Only through the procedure's G4 (isolated patch) and G5 (acceptance). After
an edit, rescan into a fresh `--out`: candidate ids are bound to the source
snapshot, so compare by declaration, rule and source span, not by id or count.

## Efficiency

- Do not dump every graph; read one candidate's bounded excerpt at a time.
- Do not rebuild rille's inventory, deduplication or counting in scripts.
- Cache by candidate id and site in the ledger instead of re-reading.
- Always pass `--limit`, `--cursor` and `--max-output-bytes`; never rely on
  unbounded output.
