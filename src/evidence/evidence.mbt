// Evidence for the existing five structural rules. A structural finding is
// never changed: semantic claims, their models, assumptions and verification
// methods are attached separately, and rewrite obligations are marked
// necessary or not. A refuted necessary obligation blocks the rewrite
// proposal; an unknown one prevents claiming it proven.

///|
fn normalize(text : String) -> String {
  let buffer = StringBuilder()
  let mut started = false
  let mut pending_space = false
  for c in text {
    if c == ' ' || c == '\n' || c == '\t' || c == '\r' {
      if started {
        pending_space = true
      }
      continue
    }
    if pending_space {
      buffer.write_char(' ')
      pending_space = false
    }
    buffer.write_char(c)
    started = true
  }
  buffer.to_string()
}

///|
fn condition_text(kind : @graph.NodeKind) -> String {
  match kind {
    If(cond~) | Guard(cond~) | ArmGuard(cond~) | While(cond~) => cond
    Match(scrutinee~) => scrutinee
    For(cond~) => cond.unwrap_or("")
    ForIn(binders~, iterable~) => "\{binders} in \{iterable}"
    _ => ""
  }
}

///|
fn relative_package(module_name : String, full_path : String) -> String {
  if full_path == module_name {
    ""
  } else if full_path.has_prefix(module_name + "/") {
    full_path.clamped_view(start=module_name.length() + 1).to_owned()
  } else {
    full_path
  }
}

///|
priv struct Context {
  normalized : String
  span : @source.Span
  fact : @semantic.ConditionFact?
  model : @semantic.SemanticModel?
  region_kind : String?
  error : String?
}

///|
fn context_of(
  scan : @scan.ScanResult,
  index : @semantic.SemanticIndex,
  repository : @inventory.Repository,
  occurrence : @scan.ScanOccurrence,
) -> Context {
  let entry_id = occurrence.entry()
  let node_id = occurrence.node()
  let mut graph : @graph.Graph? = None
  for entry in scan.entries() {
    if entry.id().text() == entry_id.text() {
      graph = entry.graph()
    }
  }
  let node = match graph {
    Some(graph) => graph.node(node_id)
    None => None
  }
  let mut text = ""
  let mut span = occurrence.span()
  match node {
    Some(node) => {
      text = condition_text(node.kind())
      span = node.span
    }
    None => ()
  }
  let site = occurrence.site()
  let key = @semantic.FunctionKey::new(
    package_path=relative_package(
      repository.module_name(),
      site.function.package_path,
    ),
    name=site.function.name,
  )
  let model = index.model(key)
  let mut fact : @semantic.ConditionFact? = None
  let mut region_kind : String? = None
  let mut error : String? = None
  match model {
    None => error = Some("no semantic model for \{key.text()}")
    Some(model) => {
      let target = normalize(text)
      for condition in model.conditions() {
        if normalize(condition.text()) == target &&
          condition.span().start_line == span.start_line {
          fact = Some(condition)
        }
      }
      match fact {
        None =>
          error = Some(
            "no semantic condition matching `\{target}` at \{span.file}:\{span.start_line}",
          )
        Some(condition) => {
          let regions = model.regions()
          let region = condition.region()
          if region >= 0 && region < regions.length() {
            region_kind = Some(regions[region].kind().name())
          }
        }
      }
    }
  }
  { normalized: normalize(text), span, fact, model, region_kind, error, }
}

///|
fn binding_order(id : @syntax.BindingId) -> String {
  "\{id.function_ordinal}:\{id.binder_ordinal}"
}

///|
fn binding_ids(fact : @semantic.ConditionFact) -> Array[@syntax.BindingId] {
  let ids = fact.bindings().map(f => f.binding())
  ids.sort_by((a, b) => binding_order(a).compare(binding_order(b)))
  ids
}

///|
fn same_binding_set(
  ids : Array[@syntax.BindingId],
  other : Array[@syntax.BindingId],
) -> Bool {
  ids.length() == other.length() && ids.iter().all(id => other.contains(id))
}

///|
fn same_ids(
  left : @semantic.ConditionFact,
  right : @semantic.ConditionFact,
) -> Bool {
  same_binding_set(binding_ids(left), binding_ids(right))
}

///|
fn same_reaching(
  left : @semantic.ConditionFact,
  right : @semantic.ConditionFact,
) -> Bool {
  let left_facts = left.bindings()
  let right_facts = right.bindings()
  if left_facts.length() != right_facts.length() {
    return false
  }
  for fact in left_facts {
    let mut matched = false
    for other in right_facts {
      if other.binding() == fact.binding() {
        matched = true
        if fact.definitions() != other.definitions() {
          return false
        }
      }
    }
    if !matched {
      return false
    }
  }
  true
}

///|
fn all_stable(fact : @semantic.ConditionFact) -> Bool {
  fact.bindings().iter().all(f => f.stable())
}

///|
fn model_ref(model : @semantic.SemanticModel) -> @dataset.ModelRef? {
  match model.domain_model() {
    None => None
    Some(domain) =>
      Some(
        @dataset.ModelRef::new(
          id=domain.id(),
          kind=domain.kind(),
          assumptions=domain.assumptions(),
          domain=domain.domain().variables().map(v => v.name()),
        ),
      )
  }
}

///|
fn judgement_proven(details : String) -> @dataset.Judgment {
  Proven(verification=details)
}

///|
fn judgement_refuted(reason : String) -> @dataset.Judgment {
  Refuted(counterexample=[], reason~)
}

///|

///|
fn from_reason(decision : @reason.Decision) -> @dataset.Judgment {
  match decision {
    @reason.Decision::Proven(proof~, ..) =>
      Proven(
        verification="\{proof.verification_method()} over \{proof.assignments_checked()} assignments of domain \{proof.domain_size()}",
      )
    @reason.Decision::Refuted(counterexample~) =>
      Refuted(
        counterexample~,
        reason="a satisfying assignment refutes the implication",
      )
    @reason.Decision::Unknown(reason~) => Unknown(reason~)
  }
}

///|
fn record(
  candidate : @dataset.Candidate,
  proposition : String,
  judgment : @dataset.Judgment,
  model : @dataset.ModelRef?,
  assumptions : Array[String],
  verification_method : String,
  necessary : Bool,
  details : String,
) -> @dataset.EvidenceRecord {
  let digest = @inventory.digest_text(
    candidate.id().text() +
    "|" +
    proposition +
    "|" +
    judgment.text() +
    "|" +
    details,
  )
  @dataset.EvidenceRecord::new(
    id=@dataset.EvidenceId::new(candidate=candidate.id().text(), digest~),
    candidate=candidate.id(),
    proposition~,
    judgment~,
    model~,
    assumptions~,
    verification_method~,
    necessary~,
    details~,
  )
}

///|
fn aggregate(records : Array[@dataset.EvidenceRecord]) -> @dataset.Judgment {
  let necessary = records.filter(r => r.necessary())
  if necessary.length() == 0 {
    return Unknown(reason="no necessary obligation set was checked")
  }
  let refuted : Array[String] = []
  let unknown : Array[String] = []
  for record in necessary {
    match record.judgment() {
      Proven(_) => ()
      Refuted(reason~, ..) => refuted.push(reason)
      Unknown(reason~) => unknown.push(reason)
    }
  }
  if refuted.length() > 0 {
    Refuted(counterexample=[], reason=refuted.join("; "))
  } else if unknown.length() > 0 {
    Unknown(reason=unknown.join("; "))
  } else {
    Proven(
      verification="every necessary obligation has an independent verification",
    )
  }
}

///|
fn average_presence(contexts : Array[Context]) -> Bool {
  contexts.iter().all(c => c.fact is Some(_) && c.error is None)
}

///|
fn repeated_condition_evidence(
  candidate : @dataset.Candidate,
  contexts : Array[Context],
) -> Array[@dataset.EvidenceRecord] {
  let records : Array[@dataset.EvidenceRecord] = []
  let model = if contexts.length() > 0 {
    match contexts[0].model {
      Some(model) => model_ref(model)
      None => None
    }
  } else {
    None
  }
  let assumptions = match model {
    Some(model) => model.assumptions().collect()
    None => []
  }
  // Text equality is structural: normalized condition text.
  let same_text = contexts
    .iter()
    .all(c => c.normalized == contexts[0].normalized)
  records.push(
    record(
      candidate,
      "same_condition_text",
      if same_text {
        judgement_proven("normalized condition text equality")
      } else {
        judgement_refuted("the normalized condition texts differ")
      },
      model,
      assumptions,
      "normalized_text_equality",
      false,
      contexts.map(c => c.normalized).join(" | "),
    ),
  )
  if !average_presence(contexts) {
    let reason = contexts.filter_map(c => c.error).join("; ")
    let reason = if reason == "" {
      "at least one occurrence has no semantic condition"
    } else {
      reason
    }
    for
      proposition in [
        "same_lexical_bindings", "same_reaching_definition", "value_stability", "region_compatibility",
        "same_runtime_value", "predicate_equivalence",
      ] {
      records.push(
        record(
          candidate,
          proposition,
          Unknown(reason~),
          model,
          assumptions,
          "not_run",
          proposition == "same_runtime_value" ||
          proposition == "predicate_equivalence",
          reason,
        ),
      )
    }
    return records
  }
  let facts = contexts.map(c => c.fact.unwrap())
  // Lexical binding correspondence.
  let bindings_same = facts.iter().all(f => same_ids(f, facts[0]))
  records.push(
    record(
      candidate,
      "same_lexical_bindings",
      if bindings_same {
        judgement_proven("the lexical binding sets are equal")
      } else {
        judgement_refuted(
          "the lexical binding sets differ (shadowing or different locals)",
        )
      },
      model,
      assumptions,
      "lexical_binding_set_equality",
      false,
      facts.map(f => binding_ids(f).map(binding_order).join(",")).join(" | "),
    ),
  )
  // Reaching-definition correspondence.
  let reaching_same = facts.iter().all(f => same_reaching(f, facts[0]))
  records.push(
    record(
      candidate,
      "same_reaching_definition",
      if reaching_same {
        judgement_proven("the reaching definition ids are equal")
      } else {
        judgement_refuted(
          "a referenced binding has a different reaching definition",
        )
      },
      model,
      assumptions,
      "acyclic_reaching_definition_comparison",
      false,
      facts
      .map(f => {
        f
        .bindings()
        .map(v => v.definitions().map(d => d.to_string()).join(","))
        .join(";")
      })
      .join(" | "),
    ),
  )
  // Value stability.
  let stable = facts.iter().all(all_stable)
  let unstable_reason = if stable {
    ""
  } else {
    "a referenced value is assigned, loop-joined, or invalidated by an unknown call"
  }
  records.push(
    record(
      candidate,
      "value_stability",
      if stable {
        judgement_proven(
          "every referenced binding has one stable reaching definition",
        )
      } else {
        judgement_refuted(unstable_reason)
      },
      model,
      assumptions,
      "reaching_definition_stability",
      true,
      facts.map(f => f.bindings().map(v => v.reason()).join(";")).join(" | "),
    ),
  )
  // Region compatibility.
  let regions = contexts.map(c => c.region_kind.unwrap_or("unknown"))
  let regions_same = regions.iter().all(r => r == regions[0])
  records.push(
    record(
      candidate,
      "region_compatibility",
      if regions_same {
        judgement_proven("the conditions are in the same execution-region kind")
      } else {
        judgement_refuted(
          "the conditions are in different execution-region kinds",
        )
      },
      model,
      assumptions,
      "region_kind_equality",
      false,
      regions.join(" | "),
    ),
  )
  // Same runtime value: binding + reaching definition + stability.
  let runtime = if !bindings_same {
    judgement_refuted("the lexical bindings differ")
  } else if !reaching_same {
    judgement_refuted("the reaching definitions differ")
  } else if !stable {
    judgement_refuted("a referenced value is not stable")
  } else {
    judgement_proven(
      "same lexical bindings, same reaching definitions, and stable values",
    )
  }
  records.push(
    record(
      candidate, "same_runtime_value", runtime, model, assumptions, "binding_and_reaching_definition_conjunction",
      true, "SameBinding + SameReachingDefinition + stability",
    ),
  )
  // Predicate equivalence only when both formulas are in the same finite
  // Boolean model. Opaque atoms are never treated as Boolean variables.
  let (formula_left, formula_right) = match
    (facts[0].formula(), facts[1].formula()) {
    (Some(left), Some(right)) => (Some(left), Some(right))
    _ => (None, None)
  }
  let predicate : @dataset.Judgment = match (formula_left, formula_right) {
    (Some(left), Some(right)) => {
      let first_model = contexts[0].model.unwrap().domain_model()
      let second_model = contexts[1].model.unwrap().domain_model()
      match (first_model, second_model) {
        (Some(first), Some(second)) => {
          let compatible = try first.compatible(second) catch {
            _ => false
          } noraise {
            _ => true
          }
          if compatible {
            from_reason(@reason.equivalent(first, left, right))
          } else {
            Unknown(reason="the condition models are incompatible")
          }
        }
        _ => Unknown(reason="no finite Boolean model")
      }
    }
    _ =>
      Unknown(
        reason="at least one condition is outside the finitely supported Boolean subset",
      )
  }
  let predicate_details = match predicate {
    Proven(verification~) => verification
    Refuted(reason~, ..) => reason
    Unknown(reason~) => reason
  }
  records.push(
    record(
      candidate, "predicate_equivalence", predicate, model, assumptions, "exhaustive_finite_boolean_enumeration",
      true, predicate_details,
    ),
  )
  // Unsupported reasons are recorded explicitly, not folded into a proof.
  let unsupported = contexts
    .filter_map(c => {
      match c.fact {
        Some(f) if f.unsupported().length() > 0 =>
          Some(f.unsupported().join("; "))
        _ => None
      }
    })
    .join(" | ")
  if unsupported != "" {
    records.push(
      record(
        candidate,
        "unsupported_semantics",
        Unknown(reason=unsupported),
        model,
        assumptions,
        "explicit_unsupported_record",
        false,
        unsupported,
      ),
    )
  }
  records
}

///|
fn region_effects_at(
  model : @semantic.SemanticModel,
  span : @source.Span,
) -> Array[@semantic.RegionEffect] {
  model
  .region_effects()
  .filter(effect => effect.span().start_line == span.start_line)
}

///|
fn shape_evidence(
  candidate : @dataset.Candidate,
  contexts : Array[Context],
) -> Array[@dataset.EvidenceRecord] {
  let records : Array[@dataset.EvidenceRecord] = []
  let model = if contexts.length() > 0 {
    match contexts[0].model {
      Some(model) => model_ref(model)
      None => None
    }
  } else {
    None
  }
  let assumptions = match model {
    Some(model) => model.assumptions().collect()
    None => []
  }
  if !average_presence(contexts) {
    let reason = contexts.filter_map(c => c.error).join("; ")
    records.push(
      record(
        candidate,
        "region_compatibility",
        Unknown(reason~),
        model,
        assumptions,
        "not_run",
        false,
        reason,
      ),
    )
    records.push(
      record(
        candidate,
        "same_effect_categories",
        Unknown(reason~),
        model,
        assumptions,
        "not_run",
        false,
        reason,
      ),
    )
    return records
  }
  let regions = contexts.map(c => c.region_kind.unwrap_or("unknown"))
  let regions_same = regions.iter().all(r => r == regions[0])
  records.push(
    record(
      candidate,
      "region_compatibility",
      if regions_same {
        judgement_proven("the sites are in the same execution-region kind")
      } else {
        judgement_refuted("the sites are in different execution-region kinds")
      },
      model,
      assumptions,
      "region_kind_equality",
      false,
      regions.join(" | "),
    ),
  )
  let effect_sets : Array[Array[@flow.EffectKind]] = []
  for context in contexts {
    match context.model {
      Some(model) => {
        let effects = region_effects_at(model, context.span)
        let kinds : Array[@flow.EffectKind] = []
        for effect in effects {
          for kind in effect.effect().effect().kinds() {
            if !kinds.contains(kind) {
              kinds.push(kind)
            }
          }
        }
        effect_sets.push(kinds)
      }
      None => effect_sets.push([])
    }
  }
  let effects_same = effect_sets
    .iter()
    .all(e => {
      let first = effect_sets[0]
      e.length() == first.length() && e.iter().all(k => first.contains(k))
    })
  records.push(
    record(
      candidate,
      "same_effect_categories",
      if effects_same {
        judgement_proven("the region effect-category sets are equal")
      } else {
        judgement_refuted("the region effect-category sets differ")
      },
      model,
      assumptions,
      "effect_category_set_equality",
      false,
      effect_sets.map(kinds => kinds.map(k => k.name()).join(",")).join(" | "),
    ),
  )
  records.push(
    record(
      candidate,
      "behavior_equivalence",
      Unknown(
        reason="equal shapes and equal effect categories do not imply equal behavior",
      ),
      model,
      assumptions,
      "not_claimed",
      true,
      "shape and effect categories are structural observations",
    ),
  )
  records
}

///|
fn finding_for(
  scan : @scan.ScanResult,
  candidate : @dataset.Candidate,
) -> @scan.ScanFinding? {
  for finding in scan.findings() {
    if finding.rule_id() == candidate.rule().id() &&
      finding.summary() == candidate.summary() &&
      finding.occurrences().collect().length() ==
      candidate.occurrences().collect().length() {
      return Some(finding)
    }
  }
  None
}

///|
/// Computes and attaches evidence for every candidate in the dataset. Only
/// the functions named by candidates are parsed and analyzed.
pub fn enrich(
  dataset : @dataset.Dataset,
  scan : @scan.ScanResult,
  repository : @inventory.Repository,
) -> Unit {
  let keys : Array[@semantic.FunctionKey] = []
  for candidate in dataset.candidates() {
    for site in candidate.sites() {
      let key = @semantic.FunctionKey::new(
        package_path=site.function_package,
        name=site.function_name,
      )
      if !keys.contains(key) {
        keys.push(key)
      }
    }
  }
  let index = @semantic.SemanticIndex::build(repository, keys)
  for candidate in dataset.candidates() {
    let finding = match finding_for(scan, candidate) {
      Some(finding) => finding
      None => continue
    }
    let contexts = finding
      .occurrences()
      .map(occurrence => context_of(scan, index, repository, occurrence))
      .collect()
    let records = match candidate.rule().id() {
      "structural/repeated_condition_text" =>
        repeated_condition_evidence(candidate, contexts)
      "structural/similar_branch_shape" | "structural/similar_loop_shape" =>
        shape_evidence(candidate, contexts)
      _ => []
    }
    if records.length() > 0 {
      dataset.attach_evidence(candidate.id(), records)
      let correctness = aggregate(records)
      dataset.set_correctness(candidate.id(), correctness)
      dataset.set_benefit(
        candidate.id(),
        OccurrenceCount(count=candidate.occurrences().collect().length()),
      )
    }
  }
  dataset.refresh_statistics()
}
