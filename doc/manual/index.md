# rille

This manual documents the `0.0.5` release of `Luna-Flow/rille`. Compact
findings, `obligations`, `coverage` and the investigation ledger are new in
0.0.5; the `0.0.4` package does not have them. Before 0.1, releases may break
compatibility: see the [release lifecycle](release-lifecycle.md).

## Overview

`rille` draws the decision graph of a MoonBit function from its source: the
tests the function makes, its early exits and its calls, in the order the
flow meets them, each with the text as written and its position. Calls into
functions of the same module are followed to a depth limit. The graph is a
JSON document with stable ids, and the same graph can be printed as a list
of tests, Mermaid, Graphviz DOT or a plain text tree. Every output names its
producer: the version and commit of rille and the commit of the module it
read.

The tool reads syntax only. It never guesses: a call it cannot resolve from
what is written stays in the graph, marked unresolved, with the reason.

v0.0.4 added a target-aware repository inventory, scoped scans, a persistent
`rille.analysis/2` dataset with bounded queries, a parser-free semantic
projection, conservative reaching definitions and effects, finite Boolean
decisions, and evidence attached to the existing five structural rules. A
structural candidate is still a hypothesis; semantic claims are separate and
carry their model, assumptions and verification method.

v0.0.5 adds bounded summaries, compact and grouped candidate queries, exact
output byte budgets, coverage accounting, exact declaration and site
identities, per-candidate rewrite obligations and an append-only
investigation ledger. No command certifies that a transformation is correct.

## Install

`rille` runs from the Mooncakes registry under `moonx`:

```bash
moonx Luna-Flow/rille/cmd/rille@0.0.5 help
```

Under a policy that allows reading the module (see the
[command line tutorial](tutorial/cmd/rille.md)), the wasm build runs
sandboxed:

```bash
moonx --experimental-policy "$POLICY" \
  Luna-Flow/rille/cmd/rille@0.0.5 <command>
```

or from a checkout:

```bash
git clone https://github.com/Luna-Flow/rille
cd rille
moon run src/cmd/rille -- help
```

The module needs the MoonBit toolchain with `moonc` 1.0.0-rc1 or later.

## Layers

| Layer | Package | Responsibility |
| --- | --- | --- |
| Vocabulary | `source` | `SourceFile`, `Span` |
| Syntax | `syntax` | the only importer of `moonbitlang/parser`: diagnostics and rille's view of a file |
| Configuration | `config` | `moon.mod` and `moon.pkg`: module name and version, imports, target files |
| Model | `graph` | node and edge kinds, `FnKey`, `SiteId`, `NodeId`, `Graph`, `GraphBuilder`, `Producer`, JSON form |
| Resolution | `resolve` | names to definitions; unresolved as a value with its reason |
| Walk | `walk` | the view of a body to a graph, through `GraphBuilder` |
| Rendering | `render` | text tree, test list, Mermaid and DOT, from the graph alone |
| Inventory | `inventory` | target-aware repository, files, declarations, selection, accounting |
| Scan | `scan` | repository/package/file/function scans, coverage, deduplicated findings |
| Dataset | `dataset` | `rille.analysis/2`, candidate identity, bounded queries |
| Semantic | `semantic` | bindings, reaching definitions, regions, effects |
| Reasoning | `reason` | finite Boolean decisions by exhaustive enumeration |
| Evidence | `evidence` | propositions and rewrite obligations for structural findings |
| Edge | `cmd/rille` | arguments, files (the module, its git commit), printing |

Dependencies point downward: `source` depends on nothing; `syntax`,
`config` and `graph` on `source` at most; `resolve` on `syntax` and
`graph`; `walk` on `resolve`; `render` on `graph`; `inventory` on `source`,
`syntax` and `config`; `scan` on `inventory`, `resolve` and `walk`;
`semantic` on `syntax`, `flow` and `reason`; `dataset` on `inventory` and
`scan`; `evidence` on `dataset`, `semantic` and `reason`; only `cmd/rille`
reads files or prints.

## Pages

| Package | Tutorial | API | Design |
| --- | --- | --- | --- |
| `source`: files and spans | [tutorial](tutorial/source.md) | [API](api/source.md) | [design](design/source.md) |
| `syntax`: the parser, behind rille's own values | [tutorial](tutorial/syntax.md) | [API](api/syntax.md) | [design](design/syntax.md) |
| `config`: `moon.mod` and `moon.pkg` | [tutorial](tutorial/config.md) | [API](api/config.md) | [design](design/config.md) |
| `graph`: the decision graph and its JSON form | [tutorial](tutorial/graph.md) | [API](api/graph.md) | [design](design/graph.md) |
| `resolve`: names to definitions | [tutorial](tutorial/resolve.md) | [API](api/resolve.md) | [design](design/resolve.md) |
| `walk`: a function's decision graph | [tutorial](tutorial/walk.md) | [API](api/walk.md) | [design](design/walk.md) |
| `render`: text, Mermaid and DOT | [tutorial](tutorial/render.md) | [API](api/render.md) | [design](design/render.md) |
| `query`: derived views of a graph | — | [API](api/query.md) | [design](design/query.md) |
| `audit`: rules, findings and the `rille.audit/1` document | — | [API](api/audit.md) | [design](design/audit.md) |
| `flow`: effect summaries (provisional) | — | [API](api/flow.md) | [design](design/flow.md) |
| `inventory`: the repository for one target | — | [API](api/inventory.md) | [design](design/inventory.md) |
| `scan`: scoped scans and coverage | [workflow](tutorial/workflow.md) | [API](api/scan.md) | — |
| `dataset`: the persistent analysis | [workflow](tutorial/workflow.md) | [API](api/dataset.md) | [design](design/dataset.md) |
| `semantic`: local facts | — | [API](api/semantic.md) | [design](design/semantic.md) |
| `reason`: finite Boolean decisions | — | [API](api/reason.md) | [design](design/reason.md) |
| `evidence`: claims and obligations | [workflow](tutorial/workflow.md) | [API](api/evidence.md) | [design](design/evidence.md) |
| `cmd/rille`: the command line | [tutorial](tutorial/cmd/rille.md) | [API](api/cmd/rille.md) | [design](design/cmd/rille.md) |

Design note under review: [structural identity and invocation
context](design/identity.md) (sites and ids, filtering in presentation).
Guide: [verification against hand-drawn graphs](verification.md), the
acceptance of v0 on two decision graphs of floating, re-run when arm guards
became tests. Policy: the [release lifecycle](release-lifecycle.md), what
each stage of the version history promises about compatibility.

## Exported items

- `source`: `SourceFile`, `Span`
- `syntax`: `parse`, `ParsedFile`, `Item`, `FunctionDef`, `Owner`, `Body`,
  `TypeName`, `Binder`, `Expr`, `Callee`, `Arm`, `Guarded`, `Diagnostic`,
  `diagnostics`
- `config`: `module_info`, `ModuleInfo`, `package_config`, `PackageConfig`,
  `TargetCondition`, `is_code_file`, `ConfigError`
- `graph`: `FnKey`, `SiteId`, `NodeId`, `NodeKind`, `EdgeKind`,
  `Resolution`, `Unresolved`, `TargetChoice`, `Node`, `Edge`, `Graph`,
  `GraphBuilder`, `GraphError`, `Producer`, `Commit`, `schema_version`
- `resolve`: `Workspace`, `PackageSource`, `Resolver`, `Definition`,
  `WrittenType`
- `walk`: `draw`, `draw_with`, `DrawError`
- `render`: `text_tree`, `test_list`, `test_list_view`, `mermaid`, `dot`,
  `default_width`
- `query`: `GraphIndex`, `ExpansionGroup`
- `audit`: `Subject`, `Rule`, `RuleSet`, `Finding`, `RuleReport`, `RunReport`,
  `RuleExecution`, `RuleStatus`, `FindingError`, `BatchEntry`, `EntryAudit`,
  `EntryOutcome`, `AuditBatch`
- `audit/structural`: `repeated_condition_text`, `deep_nesting`,
  `decision_density`, `similar_branch_shape`, `similar_loop_shape`,
  `RuleArgError`
- `flow`: `EffectKind`, `Effect` (provisional)

## Where to read next

- To read a graph in a program: the [graph tutorial](tutorial/graph.md).
- To see how ids are made and which invariants hold: the
  [graph design](design/graph.md); for the proposed use of sites and ids
  across call sites (under review): the
  [identity note](design/identity.md).
- To draw a function in a program: the [walk tutorial](tutorial/walk.md).
- To see which calls rille follows: the [resolve design](design/resolve.md).
- To see how rille was checked against hand-drawn graphs: the
  [verification](verification.md).
- To run the tool and cite what produced a graph: the
  [command line](tutorial/cmd/rille.md).

## Validation

```bash
moon check --target all
moon test
```

`just ready` runs these together with formatting, `moon info` and coverage.
