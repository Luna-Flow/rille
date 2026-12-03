# `semantic`: API

- `SemanticIndex::build(repository, keys)` — parse only files that contain a
  requested function; `model(key)` computes and caches one model.
- `SemanticModel::params`, `bindings`, `definitions`, `conditions`,
  `regions`, `region_effects`, `effect`, `bool_domain`, `domain_model`,
  `diagnostics`, `loop_conservative`.
- `ConditionFact` — text, span, region, Boolean formula (when supported),
  atoms, referenced `ValueFact`s and unsupported reasons.
- `ValueFact` — binding, reaching-definition ids, stability and reason.
- `Region`, `RegionKind` — execution regions; `RegionEffect` — effect
  summary per structurally-delimited region.
- `EffectSummary` — `flow.Effect` plus explicit reasons.
- `Binding`, `Definition`, `BindingKind`, `FunctionKey`.

The supported subset and its limits are in [design](../design/semantic.md).
