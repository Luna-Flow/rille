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
  entry_by_id : Map[@scan.EntryId, @scan.ScannedEntry],
  index : @semantic.SemanticIndex,
  occurrence : @scan.ScanOccurrence,
) -> Context {
  let entry = match entry_by_id.get(occurrence.entry()) {
    Some(entry) => entry
    None =>
      return context_error(
        occurrence, "the occurrence's entry is not part of this scan",
      )
  }
  let graph = match entry.graph() {
    Some(graph) => graph
    None => return context_error(occurrence, "the entry has no graph")
  }
  let node = match graph.node(occurrence.node()) {
    Some(node) => node
    None =>
      return context_error(
        occurrence, "the occurrence node is not a node of the entry's graph",
      )
  }
  if node.site != occurrence.site() || node.span != occurrence.span() {
    return context_error(
      occurrence, "the occurrence site or span does not match its graph node",
    )
  }
  let text = condition_text(node.kind())
  let span = node.span
  let declaration = occurrence.declaration()
  let mut model : @semantic.SemanticModel? = None
  let mut fact : @semantic.ConditionFact? = None
  let mut region_kind : String? = None
  let mut error : String? = None
  match declaration {
    None => error = Some("the occurrence has no exact declaration identity")
    Some(declaration) => {
      if node.site.function.name != declaration.display_name() {
        return context_error(
          occurrence, "the graph node belongs to another declaration",
        )
      }
      let key = @semantic.FunctionKey::from_declaration(declaration)
      match index.model(key) {
        None => error = Some("no semantic model for " + key.text())
        Some(semantic_model) => {
          model = Some(semantic_model)
          let target = normalize(text)
          let matches : Array[@semantic.ConditionFact] = []
          for condition in semantic_model.conditions() {
            if condition.span() == span && normalize(condition.text()) == target {
              matches.push(condition)
            }
          }
          match matches {
            [condition] => {
              fact = Some(condition)
              let regions = semantic_model.regions()
              let region = condition.region()
              if region >= 0 && region < regions.length() {
                region_kind = Some(regions[region].kind().name())
              }
            }
            [] =>
              error = Some(
                "no semantic condition at " +
                span.start_text() +
                " in " +
                key.text(),
              )
            _ =>
              error = Some(
                "ambiguous semantic anchor: " +
                matches.length().to_string() +
                " conditions at " +
                span.start_text(),
              )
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
          id=domain.identity_text(),
          kind=domain.kind(),
          assumptions=domain.assumptions(),
          domain=domain.domain().variables().map(v => v.name()),
        ),
      )
  }
}

///|
/// The exact source location of a condition site, so a reason can name the two
/// sites it compared instead of a display label or an ordinal.
fn site_text(fact : @semantic.ConditionFact) -> String {
  fact.span.file +
  ":" +
  fact.span.start_line.to_string() +
  ":" +
  fact.span.start_col.to_string() +
  "-" +
  fact.span.end_line.to_string() +
  ":" +
  fact.span.end_col.to_string()
}

///|
/// The distinct condition sites of a candidate whose formula projects into the
/// finite Boolean model, in candidate order.
///
/// Two occurrences at the same exact source location are one site, because the
/// universal proposition is about distinct sites; a site outside the subset is
/// not counted as a supported site at all, and never as an equivalent one.
fn supported_sites(contexts : Array[Context]) -> Array[Context] {
  let out : Array[Context] = []
  let seen : Map[String, Unit] = Map([])
  for context in contexts {
    match context.fact {
      Some(fact) =>
        if fact.formula() is Some(_) {
          let key = site_text(fact)
          if !seen.contains(key) {
            seen[key] = ()
            out.push(context)
          }
        }
      None => ()
    }
  }
  out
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
        "same_lexical_bindings", "same_reaching_definition", "value_stability", "same_region_kind",
        "region_compatibility", "same_runtime_value", "predicate_equivalence",
      ] {
      records.push(
        record(
          candidate,
          proposition,
          Unknown(reason~),
          model,
          assumptions,
          "not_run",
          // Without a transformation there is no obligation contract: every
          // record here is an observation that was not established.
          false,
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
  // Value stability. A condition with no supported binding has no referenced
  // value to be stable, and an unsupported expression is not a pure one, so
  // neither an empty binding list nor an opaque expression is evidence.
  let no_bindings = facts.iter().any(f => binding_ids(f).length() == 0)
  let unsupported_expression = facts
    .iter()
    .any(f => f.unsupported().length() > 0)
  let stable = !no_bindings &&
    !unsupported_expression &&
    facts.iter().all(all_stable)
  let unstable_reason = if no_bindings {
    "at least one condition has no supported Boolean binding, so there is no referenced value to analyze"
  } else if unsupported_expression {
    "at least one condition expression is outside the supported subset, so its stability is not established"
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
        Unknown(reason=unstable_reason)
      },
      model,
      assumptions,
      "reaching_definition_stability",
      false,
      facts.map(f => f.bindings().map(v => v.reason()).join(";")).join(" | "),
    ),
  )
  let region_kinds = contexts.map(c => c.region_kind)
  let region_text = region_kinds
    .map(kind => {
      match kind {
        Some(name) => name
        None => "unknown"
      }
    })
    .join(" | ")
  records.push(
    record(
      candidate,
      "same_region_kind",
      region_kind_judgment(region_kinds),
      model,
      assumptions,
      "region_kind_equality",
      false,
      region_text,
    ),
  )
  // Equal region kinds do not say anything about execution frequency or
  // control dependence, so this observation is never promoted to a proof.
  records.push(
    record(
      candidate,
      "region_compatibility",
      Unknown(
        reason="kind equality does not establish execution frequency or control dependence",
      ),
      model,
      assumptions,
      "not_claimed",
      false,
      region_text,
    ),
  )
  // Same runtime value is never proven here. The binding facts describe
  // references, not the value of an arbitrary expression, and a different
  // reaching definition is not a concrete value difference.
  let runtime : @dataset.Judgment = if !bindings_same {
    Unknown(reason="the lexical bindings differ; no runtime value was compared")
  } else if !reaching_same {
    Unknown(
      reason="the reaching definitions differ; no runtime value was compared",
    )
  } else if !stable {
    Unknown(
      reason="a referenced value is not stable; no runtime value was compared",
    )
  } else {
    Unknown(
      reason="same bindings, same reaching definitions and stable values were established, but no runtime value is computed in this release",
    )
  }
  records.push(
    record(
      candidate, "same_runtime_value", runtime, model, assumptions, "not_claimed",
      false, "binding and reaching-definition comparison only",
    ),
  )
  // Predicate equivalence means one thing only: for every assignment of the
  // model, both condition formulas take the same value. It is never qualified
  // by the path that reaches a site - two conditions can agree on the
  // intersection of their paths and still differ everywhere else, and a
  // conjunction of two incompatible paths is false, which would make any pair
  // vacuously "equivalent". A local, path-conditioned fact is a different
  // proposition and is recorded separately.
  let sites = supported_sites(contexts)
  // A condition that could not be projected is named in the reason: the old
  // wording called that "outside the subset", and it is still the most
  // informative thing to say when a candidate has too few supported sites.
  let outside = contexts.filter_map(context => {
    match context.fact {
      None => Some("the occurrence has no semantic condition")
      Some(fact) =>
        if fact.formula() is None {
          if fact.unsupported().length() > 0 {
            Some(fact.unsupported().join("; "))
          } else {
            Some("its expression is not in the Boolean subset")
          }
        } else {
          None
        }
    }
  })
  ignore(outside)
  let mut predicate : @dataset.Judgment = Unknown(
    reason=if outside.length() > 0 {
      "at least one condition is outside the finitely supported Boolean subset"
    } else {
      "fewer than two distinct condition sites project into the finite Boolean model"
    },
  )
  if sites.length() >= 2 {
    let mut refutation : @dataset.Judgment? = None
    let blockers : Array[String] = []
    let mut proven = 0
    for i in 1..<sites.length() {
      let first = sites[0]
      let other = sites[i]
      match (first.fact, first.model, other.fact, other.model) {
        (
          Some(first_fact),
          Some(first_model),
          Some(other_fact),
          Some(other_model),
        ) =>
          match
            (
              first_fact.formula(),
              other_fact.formula(),
              first_model.domain_model(),
              other_model.domain_model(),
            ) {
            (Some(left), Some(right), Some(domain), Some(other_domain)) => {
              let compatible = try domain.compatible(other_domain) catch {
                _ => false
              } noraise {
                _ => true
              }
              if !compatible {
                blockers.push(
                  site_text(other_fact) + " has an incompatible model",
                )
                continue
              }
              match from_reason(@reason.equivalent(domain, left, right)) {
                Proven(_) => proven += 1
                Refuted(counterexample~, reason~) =>
                  if refutation is None {
                    refutation = Some(
                      Refuted(
                        counterexample~,
                        reason=site_text(first_fact) +
                          " and " +
                          site_text(other_fact) +
                          " are not equivalent: " +
                          reason,
                      ),
                    )
                  }
                Unknown(reason~) => blockers.push(reason)
              }
            }
            _ =>
              blockers.push(
                site_text(other_fact) + " has no finite Boolean model",
              )
          }
        _ => blockers.push("a condition site has no semantic model")
      }
    }
    // A refutation anywhere wins: the universal proposition is false even if
    // another pair could not be decided.
    match refutation {
      Some(judgment) => predicate = judgment
      None =>
        if blockers.length() > 0 {
          predicate = Unknown(reason=blockers[0])
        } else if proven >= 1 {
          predicate = Proven(
            verification="all " +
              sites.length().to_string() +
              " condition sites are equivalent in the finite Boolean model",
          )
        }
    }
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
fn effect_kinds(
  effects : Array[@semantic.RegionEffect],
) -> Array[@flow.EffectKind] {
  let kinds : Array[@flow.EffectKind] = []
  for effect in effects {
    for kind in effect.effect().effect().kinds() {
      if !kinds.contains(kind) {
        kinds.push(kind)
      }
    }
  }
  kinds
}

///|
fn same_kinds(
  left : Array[@flow.EffectKind],
  right : Array[@flow.EffectKind],
) -> Bool {
  left.length() == right.length() &&
  left.iter().all(kind => right.contains(kind))
}

///|
fn region_effects_at(
  model : @semantic.SemanticModel,
  span : @source.Span,
) -> Array[@semantic.RegionEffect] {
  model.region_effects().filter(effect => effect.span() == span)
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
        "same_effect_kinds",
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
  let region_kinds = contexts.map(c => c.region_kind)
  let region_text = region_kinds
    .map(kind => {
      match kind {
        Some(name) => name
        None => "unknown"
      }
    })
    .join(" | ")
  records.push(
    record(
      candidate,
      "same_region_kind",
      region_kind_judgment(region_kinds),
      model,
      assumptions,
      "region_kind_equality",
      false,
      region_text,
    ),
  )
  records.push(
    record(
      candidate,
      "region_compatibility",
      Unknown(
        reason="kind equality does not establish execution frequency or control dependence",
      ),
      model,
      assumptions,
      "not_claimed",
      false,
      region_text,
    ),
  )
  let mut effect_judgment : @dataset.Judgment = Proven(
    verification="the compared regions have equal effect-kind sets",
  )
  let effect_details : Array[String] = []
  if candidate.rule().id() == "structural/similar_branch_shape" {
    for context in contexts {
      match context.model {
        None => {
          effect_judgment = Unknown(reason="no semantic model for a branch")
          break
        }
        Some(model) => {
          let effects = region_effects_at(model, context.span)
          let then_kinds = effect_kinds(
            effects.filter(effect => effect.kind() == "if_then"),
          )
          let else_kinds = effect_kinds(
            effects.filter(effect => effect.kind() == "if_else"),
          )
          if then_kinds.length() == 0 || else_kinds.length() == 0 {
            effect_judgment = Unknown(
              reason="the actual then/else region effects are unavailable",
            )
            break
          }
          effect_details.push(
            "then=" +
            then_kinds.map(k => k.name()).join(",") +
            " else=" +
            else_kinds.map(k => k.name()).join(","),
          )
          if !same_kinds(then_kinds, else_kinds) {
            effect_judgment = Refuted(
              counterexample=[],
              reason="the actual then and else regions have different effect-kind sets",
            )
            break
          }
        }
      }
    }
  } else if contexts.length() < 2 {
    effect_judgment = Unknown(
      reason="fewer than two actual loop regions were reached",
    )
  } else {
    let mut reference : Array[@flow.EffectKind]? = None
    for context in contexts {
      match context.model {
        None => {
          effect_judgment = Unknown(reason="no semantic model for a loop")
          break
        }
        Some(model) => {
          let effects = region_effects_at(model, context.span)
          let kinds = effect_kinds(
            effects.filter(effect => effect.kind() == "loop_body"),
          )
          if kinds.length() == 0 {
            effect_judgment = Unknown(
              reason="the actual loop body effect is unavailable",
            )
            break
          }
          effect_details.push("loop_body=" + kinds.map(k => k.name()).join(","))
          match reference {
            None => reference = Some(kinds)
            Some(first) =>
              if !same_kinds(first, kinds) {
                effect_judgment = Refuted(
                  counterexample=[],
                  reason="actual loop bodies have different effect-kind sets",
                )
                break
              }
          }
        }
      }
    }
  }
  records.push(
    record(
      candidate,
      "same_effect_kinds",
      effect_judgment,
      model,
      assumptions,
      "actual_region_effect_category_comparison",
      false,
      effect_details.join(" | "),
    ),
  )
  records.push(
    record(
      candidate,
      "behavior_equivalence",
      Unknown(
        reason="equal shapes and equal effect kinds do not imply equal behavior",
      ),
      model,
      assumptions,
      "not_claimed",
      true,
      "shape and effect kinds are structural observations",
    ),
  )
  records
}

///|
/// Computes and attaches evidence for every candidate in the dataset. Only
/// the functions named by candidates are parsed and analyzed.
pub fn enrich(
  dataset : @dataset.Dataset,
  scan : @scan.ScanResult,
  repository : @inventory.Repository,
) -> Unit {
  let wanted : Map[@inventory.DeclarationId, Unit] = Map([])
  for candidate in dataset.candidates() {
    for site in candidate.sites() {
      match site.declaration() {
        Some(declaration) => wanted[declaration] = ()
        None => ()
      }
    }
  }
  let declarations = dataset
    .inventory()
    .declaration_list()
    .filter(declaration => wanted.contains(declaration.id()))
  let index = @semantic.SemanticIndex::build(
    repository,
    declarations,
    snapshot_id=dataset.snapshot().id(),
  )
  // One index for the whole enrichment: an occurrence lookup must never scan
  // every entry, and a graph must be found by its exact entry identity.
  let entry_by_id : Map[@scan.EntryId, @scan.ScannedEntry] = Map([])
  for entry in scan.entries() {
    entry_by_id[entry.id()] = entry
  }
  let findings : Map[@scan.FindingKey, @scan.ScanFinding] = Map([])
  for finding in scan.findings() {
    findings[finding.key()] = finding
  }
  for candidate in dataset.candidates() {
    let finding = match dataset.finding_key(candidate.id()) {
      Some(key) =>
        match findings.get(key) {
          Some(finding) => finding
          None => continue
        }
      None => continue
    }
    let contexts = finding
      .occurrences()
      .map(occurrence => context_of(entry_by_id, index, occurrence))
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
      let correctness = match candidate.transformation() {
        Some(_) => aggregate(records)
        None =>
          Unknown(
            reason="no transformation was specified: the records are atomic observations, not an obligation contract",
          )
      }
      dataset.set_correctness(candidate.id(), correctness)
      dataset.set_benefit(
        candidate.id(),
        OccurrenceCount(count=candidate.occurrences().collect().length()),
      )
    }
  }
  dataset.refresh_statistics()
}

///|
/// An occurrence whose context cannot be established: the reason is recorded,
/// never replaced by an empty success.
fn context_error(
  occurrence : @scan.ScanOccurrence,
  message : String,
) -> Context {
  {
    normalized: "",
    span: occurrence.span(),
    fact: None,
    model: None,
    region_kind: None,
    error: Some(message),
  }
}

///|
fn region_kind_judgment(regions : Array[String?]) -> @dataset.Judgment {
  let known : Array[String] = []
  for region in regions {
    match region {
      None =>
        return Unknown(
          reason="at least one occurrence has no known execution region",
        )
      Some(kind) => known.push(kind)
    }
  }
  if known.length() == 0 {
    return Unknown(reason="no execution region was established")
  }
  let first = known[0]
  if known.iter().all(kind => kind == first) {
    Proven(
      verification="every occurrence is in the same execution-region kind (\{first})",
    )
  } else {
    Refuted(
      counterexample=[],
      reason="the occurrences are in different execution-region kinds: " +
        known.join(", "),
    )
  }
}
