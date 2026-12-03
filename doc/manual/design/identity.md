# Structural identity and invocation context

Status: design note, written after rille 0.0.2 and reviewed by the
maintainer (decisions at the end); nothing on this page is implemented
yet. It
answers priority 2 of the maintainer's comment on
[discussion 14](https://github.com/Luna-Flow/rille/discussions/14): keep the
structure of a decision apart from its occurrence in a calling context,
share the structure across call sites without losing what belongs to each
call, and filter (accessors, for example) only in presentation. The
decisions at the end of the page settle the choices it lays out.

## Design goal

When `Binary::sub_ctx` is drawn at depth 1 (floating `a3e2f0b2`), it calls
`Binary::add_ctx` twice, and the graph expands `add_ctx` at both calls: 39
tests, but only 30 distinct places in the source; 9 places appear twice.
The reader of round 2b could not see that T24 to T31 (the call at line 939)
and T32 to T39 (the call at line 941) are the same tests. Deduplicating the graph would hide that the two calls are
different: they pass different arguments, so they can reach different
branches and cost differently. The graph must keep both occurrences; the
reader must be told that they share their structure.

## The two names that exist today

Every node already has two names (see the [graph design](graph.md)):

| Name | Made from | Same for |
| --- | --- | --- |
| `site` (`SiteId`) | the function and the path of edges from its body to the node | every occurrence of that place of the source, in any graph, from any caller |
| `id` (`NodeId`) | the path of edges from the root of the graph | one occurrence: this place reached through this chain of calls |

`site` is the structural identity of a decision in its function; `id` is
its occurrence in a calling context, since the path from the root passes
through every call that led to it. In the `sub_ctx` example the two
expansions of `add_ctx` have the same 8 test sites and 16 different ids.
Nothing has to be added to the model to tell structure from occurrence; it
has to be used.

## What is per call today, and what is per site

Per site (the same at every occurrence): the kind and its text (condition,
pattern, callee as written), the span, the edges to the children by kind.

Per occurrence (can differ between two expansions of the same function):

- the `id`, and with it the test number of the human formats;
- the resolution of a call inside the callee: `expanded` at one occurrence
  can be `depth_limit` at another (the depth left differs) or `back_edge`
  (the call stack differs);
- hence the subtree below such a call: present at one occurrence, absent at
  the other;
- the call that leads to the occurrence: its own site and span. Its
  arguments are not data of the call node today: only the calls inside
  them appear, as steps before the call; an argument's text is not
  recorded.

What rille does not know today and later stages would attach:

| Information | Attached to | Why |
| --- | --- | --- |
| instruction cost of a node | `site` | the code of a place is the same at every call |
| observed counts, which arms were taken (coverage) | `id`, aggregated to `site` on demand | depends on the arguments of the call that led there |
| partition table of a function: input class to the path taken, with its evidence class (statically possible, dynamically observed, proven unreachable, unobserved and unknown) | `site` of the function's entry, under no constraint | the unit of a table is the function |
| partition table of a call | `id` of the call, derived from the function's table under that call's constraints | each call has its own argument constraints |
| a proof that a branch is unreachable | `site` when it holds for every caller, `id` when it holds under one call's constraints | the evidence states its scope |
| cost of a path through a call | `id` | the path depends on the call |

The rule: what follows from the text of the function attaches to the site;
what depends on how the function was reached attaches to the id. An
aggregation over ids of the same site is computed by the consumer, never
stored instead of the per-id values.

## A "same as" view in the presentation layer

The graph stays as it is: every expansion complete, every node with its
id. The renderers gain a view that marks repeats:

- Two expansions of the same function are *the same* when their subtrees
  have the same sequence of sites and the same resolutions, nothing less.
  The later one is marked with a reference to the first:

  ```text
  T32-T39	same as T24-T31	Binary::add_ctx	call at src/binary/context_arithmetic.mbt:941
  ```

  By default every expansion is still listed in full, with the reference
  as a comment; an option folds a repeat to its reference line.
- When the subtrees differ, even only because a call inside is
  `depth_limit` or `back_edge` at one occurrence, they are not the same and
  carry no reference.
- The JSON form does not change: a consumer finds repeats by grouping nodes
  by `site` under call nodes of the same target. A field on the call node
  (`same_as: <id of the first expansion>`) is added only when a consumer
  needs it, computed from the graph and never replacing the subtree.

## Where filtering belongs

Filtering is presentation: the graph keeps every node, because a decision
that is noise for one review (`Binary::class`, one `match self.0`) is still
a decision for performance work or semantic reasoning. A renderer may hide
nodes and must say what it hid, for example a closing line `hidden: 6
tests in Binary::class, Binary::negative (--hide)`. What to hide is an
explicit list of function names that the consumer gives, on the command
line (`--hide Binary::class,Binary::negative`) or in a file, so that the
reader can cite exactly what was hidden. Two other ways were considered:
a pattern over names (`Binary::is_*`), and a kind decided from the
structure (for example "a function whose body is one `match` on `self` with
no calls", an accessor of a representation). The list is enough for the
cases round 2b met; the kind is the most convenient and the easiest to get
wrong. rille has no such kind; if one is ever added, its definition lives
in the consuming project's file, not in rille. A hidden function's tests
keep their numbers (the numbering is the one of the
full graph), so a list with hidden rows can still be compared with a full
one.

## Boundaries

- No deduplication or filtering in the graph or its JSON form.
- No new identity: `site` and `id` are the two names; a third one (for
  example the id of the call that an occurrence belongs to) is derived, not
  stored.
- Partition tables, coverage and costs are later stages; this note only
  says which of the two names they attach to.

## Decisions (maintainer, 2026-12-02)

1. "Same" is the strict form: equal sites and equal resolutions inside the
   subtree. A repeated expansion that differs in any of them is not the
   same; the view does not mark it.
2. `--format tests` lists every expansion by default; folding a repeat to
   its reference line is an option.
3. Hiding is by an explicit list only: function names that the consumer
   gives on the command line or in a file. There is no structural
   "accessor" kind now; if one is ever added, its definition lives in the
   consuming project's file, not in rille. Hiding is presentation only;
   the graph keeps every node.
4. `same_as` is not added to the JSON form until a consumer needs it.
5. The unit of a partition table is the function entry (`site`, under no
   constraint); the table of a call is derived from it under that call's
   constraints.

## v0.0.4 dataset identity

The persistent dataset adds a third layer above `site` and graph-local
`id`: a `SiteRef` (package, function, edge path), an `OccurrenceRef`
(entry, node, site, span), and a `CandidateId` (snapshot plus a digest of
the rule, exact sites and proposition). A `NodeId` remains graph-local and
is never treated as global identity. Equal display text across revisions
is not correspondence; cross-revision matching stays explicit and
uncertain. See [dataset](dataset.md).

A candidate's exact site is the pair (owning declaration, site). The scan
builds a finding's sites from its resolved occurrences, each owned by the
declaration of the function expansion that contains it, so an inherent
method and a trait impl that print the same `T::name` give two sites even
where their site ids are equal. Every occurrence's exact site is one of the
candidate's sites, and every site has an occurrence; validation rejects a
dataset where this fails. An occurrence whose owner cannot be found keeps
no owner, the entry's structural coverage is partial, and no semantic
judgment is made about it. Its site also names that one occurrence (the
dataset field `unresolved_occurrence`, its entry id and node), because a
missing owner is no evidence that two observations of one site id are the
same declaration's site: two such occurrences are two sites, and findings
of two entries are never merged on their bare site ids. Owned sites carry
no such field, so their candidate ids are unchanged. The compact projection, the groups and
`obligations --site` count and select sites by this exact identity; a
`--site` text that names two exact sites is refused.