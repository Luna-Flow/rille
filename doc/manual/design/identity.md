# Structural identity and invocation context

Status: design note for review, written after rille 0.0.2; nothing on this
page is implemented. It
answers priority 2 of the maintainer's comment on
[discussion 14](https://github.com/Luna-Flow/rille/discussions/14): keep the
structure of a decision apart from its occurrence in a calling context,
share the structure across call sites without losing what belongs to each
call, and filter (accessors, for example) only in presentation. No code of
this priority is written before the note is reviewed.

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
| partition table of a call: input class to the path taken, with its evidence class (statically possible, dynamically observed, proven unreachable, unobserved and unknown) | `id` of the call | each call has its own argument constraints |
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
  have the same sequence of sites and the same resolutions. Then the later
  one is printed as a reference:

  ```text
  T32-T39	same as T24-T31	Binary::add_ctx	call at src/binary/context_arithmetic.mbt:941
  ```

  and, with an option, either folded to that one line or printed in full
  with the reference as a comment.
- When the subtrees differ only because a call inside is `depth_limit` or
  `back_edge` at one occurrence, the view says so (`same as T24-T31 up to
  depth`) instead of claiming they are equal.
- The JSON form does not change: a consumer finds repeats by grouping nodes
  by `site` under call nodes of the same target. If a consumer needs it, a
  field on the call node (`same_as: <id of the first expansion>`) is a
  candidate for a later schema, computed from the graph and never replacing
  the subtree.

## Where filtering belongs

Filtering is presentation: the graph keeps every node, because a decision
that is noise for one review (`Binary::class`, one `match self.0`) is still
a decision for performance work or semantic reasoning. A renderer may hide
nodes and must say what it hid, for example a closing line `hidden: 6
tests in Binary::class, Binary::negative (--hide)`. Ways to choose what to
hide, from the most explicit:

1. a list of functions (`--hide Binary::class,Binary::negative`), which the
   reader writes and can cite;
2. a pattern over function names (`--hide 'Binary::is_*'`);
3. a kind, decided from the structure: for example "a function whose body
   is one `match` on `self` with no calls", an accessor of a
   representation.

The list is enough for the cases round 2b met and states exactly what was
hidden; the kind is the most convenient and the easiest to get wrong. A
hidden function's tests keep their numbers (the numbering is the one of the
full graph), so a list with hidden rows can still be compared with a full
one.

## Boundaries

- No deduplication or filtering in the graph or its JSON form.
- No new identity: `site` and `id` are the two names; a third one (for
  example the id of the call that an occurrence belongs to) is derived, not
  stored.
- Partition tables, coverage and costs are later stages; this note only
  says which of the two names they attach to.

## Open questions for the maintainer

1. Should "same" require equal resolutions inside the subtree (the strict
   form above), or is "same sites" enough, with the differences listed?
2. Is folding (one line per repeated expansion) the default of `--format
   tests`, or an option with the full list as default?
3. Hiding: start with an explicit list only, or also a structural kind such
   as "accessor"? If a kind, should its definition be a fixed rule of rille
   or a file of the consuming project?
4. Should the JSON form carry `same_as` on call nodes now, or only when a
   consumer needs it?
5. For partition tables: is the unit the call (`id` of a call node, the
   table of its callee under that call's arguments) or the function entry
   (`site` of the function, the table under no constraint), with call
   tables derived from it?
