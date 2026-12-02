# audit API

## Purpose

`audit` is the rule algebra over a subject: an ordered `RuleSet` of
deterministic checks, each returning a `RuleReport` (complete, partial or
skipped) with `Finding`s and diagnostics. `audit/structural` holds the
experimental structural rules. A finding is a structural observation, never a
proof of a defect or a rewrite.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/audit",
  "Luna-Flow/rille/audit/structural",
}
```

## Rule algebra (`audit`)

```mbti
pub struct Subject
pub struct Rule
pub struct RuleSet
pub struct Finding
pub struct RuleReport
pub struct RunReport
pub struct RuleExecution
pub suberror FindingError { InvalidAnchor; EmptyAnchors }
pub(all) enum RuleStatus { Complete; Partial; Skipped }
pub fn Subject::new(@graph.Graph, @graph.Producer) -> Self
pub fn Subject::graph(Self) -> @graph.Graph
pub fn Subject::index(Self) -> @query.GraphIndex
pub fn Subject::producer(Self) -> @graph.Producer
pub fn Rule::new(id~ : String, version~ : String, check~ : (Subject) -> RuleReport) -> Self
pub fn Rule::id(Self) -> String
pub fn Rule::version(Self) -> String
pub fn RuleSet::empty() -> Self
pub fn RuleSet::singleton(Rule) -> Self
pub fn RuleSet::combine(Self, Self) -> Self
pub fn RuleSet::run(Self, Subject) -> RunReport
pub fn RuleReport::status(Self) -> RuleStatus
pub fn RuleReport::findings(Self) -> Iter[Finding]
pub fn RuleReport::diagnostics(Self) -> Iter[String]
pub fn Finding::new(Subject, anchors~ : Array[@graph.NodeId], summary~ : String, evidence~ : String) -> Self raise FindingError
pub fn RuleReport::complete(Array[Finding]) -> Self
pub fn RuleReport::partial(Array[Finding], Array[String]) -> Self
pub fn RuleReport::skipped(Array[String]) -> Self
pub fn RunReport::reports(Self) -> Iter[RuleExecution]
pub fn RuleExecution::id(Self) -> String
pub fn RuleExecution::version(Self) -> String
pub fn RuleExecution::ordinal(Self) -> Int32
pub fn RuleExecution::report(Self) -> RuleReport
pub fn Finding::sites(Self) -> Iter[@graph.SiteId]
pub fn Finding::occurrences(Self) -> Iter[@graph.NodeId]
pub fn Finding::summary(Self) -> String
pub fn Finding::evidence(Self) -> String
```

`Finding::new` validates its anchors: non-empty, every one a node of the
subject's graph; the sites are derived from the owning graph. `RuleSet` is a
monoid under `combine` (ordered concatenation): `empty` is the unit, `combine`
is associative and preserves duplicate rules. The runner assigns each
execution its authoritative id, version and ordinal (from 1).

## Batch document

```mbti
pub(all) struct BatchEntry
pub(all) enum EntryOutcome { Run(@graph.Graph, RunReport); Failed(reason~ : String) }
pub struct EntryAudit
pub struct AuditBatch
pub fn BatchEntry::new(package_path~ : String, entry~ : String, depth~ : Int32) -> Self
pub fn EntryAudit::new(entry~ : BatchEntry, outcome~ : EntryOutcome) -> Self
pub fn AuditBatch::new(producer~ : @graph.Producer, module_name~ : String, target~ : String, entries~ : Array[EntryAudit]) -> Self
pub fn AuditBatch::to_json(Self) -> Json
```

`AuditBatch::to_json` is the deterministic `rille.audit/1` document, separate
from `rille.graph/1`: schema, producer, module, target, and one entry per
batch entry (entry order, then rule order, then finding order).

## Experimental structural rules (`audit/structural`)

```mbti
pub suberror RuleArgError { InvalidThreshold(what~ : String, value~ : Int32) }
pub fn repeated_condition_text(min_length~ : Int32) -> @audit.Rule raise RuleArgError
pub fn deep_nesting(min_depth~ : Int32) -> @audit.Rule raise RuleArgError
pub fn decision_density(min_decisions~ : Int32) -> @audit.Rule raise RuleArgError
pub fn similar_branch_shape() -> @audit.Rule
pub fn similar_loop_shape() -> @audit.Rule
```

Thresholds are validated at construction (non-positive raises `RuleArgError`).
Rule versions record the normalization (white space is collapsed) and the
threshold. Every finding is a structural hypothesis, scoped to a function's
own sites.

See [the design](../design/audit.md).
