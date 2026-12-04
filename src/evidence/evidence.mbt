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
priv struct Context {
  anchor : @scan.SiteAnchor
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
  {
    anchor: occurrence.anchor(),
    normalized: normalize(text),
    span,
    fact,
    model,
    region_kind,
    error,
  }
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
/// One exact supported site. The structural anchor, not the span, is identity.
priv struct PredicateSite {
  anchor : @scan.SiteAnchor
  span : @source.Span
  formula : @reason.Formula
  domain : @reason.Model
}

///|
priv struct PredicateResult {
  judgment : @dataset.Judgment
  model : @dataset.ModelRef?
  details : String
  /// The exact witness pair of a refutation; `None` otherwise.
  pair : (@scan.SiteAnchor, @scan.SiteAnchor)?
}

///|
fn predicate_anchor_text(anchor : @scan.SiteAnchor) -> String {
  let owner = match anchor.declaration() {
    Some(declaration) => declaration.canonical()
    None => "unresolved declaration"
  }
  owner + " site=" + anchor.site().to_string()
}

///|
fn predicate_model_ref(domain : @reason.Model) -> @dataset.ModelRef {
  @dataset.ModelRef::new(
    id=domain.identity_text(),
    kind=domain.kind(),
    assumptions=domain.assumptions(),
    domain=domain.domain().variables().map(v => v.name()),
  )
}

///|
fn predicate_compatible(a : @reason.Model, b : @reason.Model) -> Bool {
  try a.compatible(b) catch {
    _ => false
  } noraise {
    _ => true
  }
}

///|
fn predicate_site(context : Context) -> PredicateSite? {
  if context.error is Some(_) || context.anchor.declaration() is None {
    return None
  }
  match (context.fact, context.model) {
    (Some(fact), Some(model)) =>
      match (fact.formula(), model.domain_model()) {
        (Some(formula), Some(domain)) =>
          Some({ anchor: context.anchor, span: context.span, formula, domain, })
        _ => None
      }
    _ => None
  }
}

///|
/// Complete universal over exact sites. Unsupported occurrences are blockers,
/// not elements that can be deleted from the domain of quantification.
fn global_predicate(contexts : Array[Context]) -> PredicateResult {
  let by_anchor : Map[@scan.SiteAnchor, Array[Context]] = Map([])
  let order : Array[@scan.SiteAnchor] = []
  for context in contexts {
    match by_anchor.get(context.anchor) {
      Some(items) => items.push(context)
      None => {
        by_anchor[context.anchor] = [context]
        order.push(context.anchor)
      }
    }
  }
  let groups : Array[Array[PredicateSite]] = []
  let blockers : Array[String] = []
  let mut covered = 0
  for anchor in order {
    let items = by_anchor[anchor]
    let mut selected : PredicateSite? = None
    let mut conflict = false
    for context in items {
      match predicate_site(context) {
        None =>
          blockers.push(
            "at least one condition is outside the finitely supported Boolean subset or unresolved: " +
            predicate_anchor_text(anchor),
          )
        Some(site) =>
          match selected {
            None => selected = Some(site)
            Some(previous) =>
              if previous.span != site.span ||
                previous.formula != site.formula ||
                !predicate_compatible(previous.domain, site.domain) {
                conflict = true
              }
          }
      }
    }
    if conflict {
      blockers.push(
        "conflicting observations of one exact site: " +
        predicate_anchor_text(anchor),
      )
      continue
    }
    match selected {
      None => ()
      Some(site) => {
        covered += 1
        let mut group_index = -1
        for i in 0..<groups.length() {
          if predicate_compatible(groups[i][0].domain, site.domain) {
            group_index = i
            break
          }
        }
        if group_index < 0 {
          groups.push([site])
        } else {
          groups[group_index].push(site)
        }
      }
    }
  }
  let mut proven = 0
  // Refutation of a universal needs only one exact compatible pair. Compare
  // each group's representative to its members, even after another group
  // failed to project. The model admits at most 4096 valuations, with its
  // configured 1M-assignment budget, so no known pair can exhaust that budget
  // in the current producer. The defensive Unknown case remains explicit.
  for group in groups {
    let first = group[0]
    for i in 1..<group.length() {
      let other = group[i]
      let pair = predicate_anchor_text(first.anchor) +
        " and " +
        predicate_anchor_text(other.anchor)
      match @reason.equivalent(first.domain, first.formula, other.formula) {
        Refuted(counterexample~) => {
          let reason = pair +
            " are not equivalent: a valuation in the finite model refutes equality"
          return {
            judgment: Refuted(counterexample~, reason~),
            model: Some(predicate_model_ref(first.domain)),
            details: reason,
            pair: Some((first.anchor, other.anchor)),
          }
        }
        Proven(..) => proven += 1
        Unknown(reason~) => blockers.push(pair + ": " + reason)
      }
    }
  }
  let reason = if order.length() < 2 {
    "fewer than two distinct condition sites project into the finite Boolean model"
  } else if blockers.length() > 0 {
    blockers[0]
  } else if covered != order.length() {
    "at least one exact site is outside the finitely supported Boolean subset"
  } else if groups.length() != 1 {
    "the condition models are incompatible"
  } else if proven != order.length() - 1 {
    "not every required condition comparison was proved"
  } else {
    ""
  }
  if reason != "" {
    return {
      judgment: Unknown(reason~),
      model: None,
      details: reason,
      pair: None,
    }
  }
  let verification = "all " +
    order.length().to_string() +
    " condition sites are equivalent in the finite Boolean model"
  {
    judgment: Proven(verification~),
    model: Some(predicate_model_ref(groups[0][0].domain)),
    details: verification +
    "; exact sites: " +
    order.map(predicate_anchor_text).join(" | "),
    pair: None,
  }
}

///|
/// The global record with its exact subject. A proof's subject is exactly the
/// candidate's distinct site set, so the occurrences must cover every one of
/// those sites and nothing else; otherwise the universal was not checked over
/// the candidate and the judgment is unknown. A refutation's subject is its
/// witness pair, both members of the candidate, with the witness model.
fn global_predicate_record(
  candidate : @dataset.Candidate,
  contexts : Array[Context],
  info : SubjectInfo,
) -> @dataset.EvidenceRecord {
  let result = global_predicate(contexts)
  let sites = distinct_candidate_sites(candidate)
  let covered : Array[@dataset.SiteRef] = []
  let mut unmapped = false
  for context in contexts {
    match candidate_site(candidate, context.anchor) {
      Some(site) => if !covered.contains(site) { covered.push(site) }
      None => unmapped = true
    }
  }
  let exact_cover = !unmapped &&
    covered.length() == sites.length() &&
    sites.iter().all(site => covered.contains(site))
  let all = all_sites_subject(candidate, info)
  let (judgment, model, details, subject) = match
    (result.judgment, result.pair) {
    (Refuted(..), Some((a, b))) =>
      match (candidate_site(candidate, a), candidate_site(candidate, b)) {
        (Some(x), Some(y)) if x != y =>
          (
            result.judgment,
            result.model,
            result.details,
            @dataset.EvidenceSubject::new(
              scope=SitePair,
              sites=[x, y],
              source_snapshot=info.snapshot,
              target=info.target,
            ),
          )
        _ => {
          let reason = "the refuting pair is not a pair of the candidate's exact sites"
          (Unknown(reason~), None, reason, all)
        }
      }
    (Proven(..), _) if !exact_cover => {
      let reason = "the occurrences do not cover exactly the candidate's distinct sites"
      (Unknown(reason~), None, reason, all)
    }
    _ => (result.judgment, result.model, result.details, all)
  }
  let assumptions = match model {
    Some(model) => model.assumptions().collect()
    None => []
  }
  record_with(
    Some(subject),
    candidate,
    "predicate_equivalence",
    judgment,
    model,
    assumptions,
    "exhaustive_finite_boolean_enumeration",
    true,
    details,
  )
}

///|
fn decision_judgment(
  decision : @reason.Decision,
  claim : String,
) -> @dataset.Judgment {
  match decision {
    Proven(proof~, ..) =>
      Proven(
        verification="\{claim}: \{proof.verification_method()} checked \{proof.assignments_checked()} of \{proof.domain_size()} assignment(s) in the finite model",
      )
    Refuted(counterexample~) =>
      Refuted(
        counterexample~,
        reason="\{claim} does not hold: a valuation in the finite model is a witness",
      )
    Unknown(reason~) => Unknown(reason~)
  }
}

///|
/// The three local path propositions of each exact condition site. They are
/// about one site and its own path premise in its own model; none of them is
/// a candidate-wide proof, and none is needed by global predicate equivalence.
/// An unreachable path makes both implications unknown (`unreachable_path`),
/// never vacuously proven. A witness of satisfiability lives in the finite
/// abstraction; it does not assert that the site executes on that valuation.
fn path_records(
  candidate : @dataset.Candidate,
  contexts : Array[Context],
  info : SubjectInfo,
) -> Array[@dataset.EvidenceRecord] {
  let out : Array[@dataset.EvidenceRecord] = []
  let seen : Array[@dataset.SiteRef] = []
  let names = [
    "path_unsatisfiable", "path_implies_condition", "path_implies_negation",
  ]
  for context in contexts {
    let site = match candidate_site(candidate, context.anchor) {
      Some(site) => site
      None => continue
    }
    if seen.contains(site) {
      continue
    }
    seen.push(site)
    // Every observation of this exact site must agree on its fact; a site
    // reached through several roots has one semantic condition.
    let same = contexts.filter(c => {
      candidate_site(candidate, c.anchor) == Some(site)
    })
    let mut conflict = false
    for other in same {
      match (other.fact, context.fact) {
        (Some(a), Some(b)) =>
          if a.index() != b.index() || a.span() != b.span() {
            conflict = true
          }
        (None, None) => ()
        _ => conflict = true
      }
    }
    let domain = match context.model {
      Some(model) => model.domain_model()
      None => None
    }
    let model = match context.model {
      Some(model) => model_ref(model)
      None => None
    }
    let assumptions = match model {
      Some(model) => model.assumptions().collect()
      None => []
    }
    let (decisions, path) : (Array[@dataset.Judgment], @dataset.PathSubject) = match
      (context.fact, context.error) {
      (Some(fact), None) if !conflict => {
        let (unsat, positive, negative) = fact.local_path_decisions(domain)
        (
          [
            decision_judgment(unsat, "the path premise is unsatisfiable"),
            decision_judgment(
              positive, "the path premise implies the condition",
            ),
            decision_judgment(
              negative, "the path premise implies the negated condition",
            ),
          ],
          @dataset.PathSubject::new(
            formula=fact.path_formula_text(),
            provenance=fact.path_provenance(),
          ),
        )
      }
      _ => {
        let reason = if conflict {
          "conflicting observations of one exact site"
        } else {
          match context.error {
            Some(error) => error
            None => "no semantic condition for this site"
          }
        }
        (
          [Unknown(reason~), Unknown(reason~), Unknown(reason~)],
          @dataset.PathSubject::new(formula=None, provenance=[]),
        )
      }
    }
    let subject = @dataset.EvidenceSubject::new(
      scope=ExactSite,
      sites=[site],
      source_snapshot=info.snapshot,
      target=info.target,
      path=Some(path),
    )
    for i in 0..<3 {
      let judgment = decisions[i]
      let details = match judgment {
        Proven(verification~) => verification
        _ => judgment.reason()
      }
      out.push(
        record_with(
          Some(subject),
          candidate,
          names[i],
          judgment,
          match judgment {
            Unknown(_) if path.formula() is None => None
            _ => model
          },
          assumptions,
          "exhaustive_finite_boolean_enumeration",
          false,
          details,
        ),
      )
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
/// Where the subjects of one candidate's records live: the analysis snapshot
/// and target every subject is bound to.
priv struct SubjectInfo {
  snapshot : String
  target : String
}

///|
fn frame(text : String) -> String {
  @utf8.encode(text).length().to_string() + ":" + text
}

///|
/// The canonical framed encoding of a record's identity. Every field is a
/// length-prefixed atom, so no delimiter inside a site path, declaration or
/// message can make two different records encode the same. The subject (its
/// scope, exact sites and path) is part of the identity, so two records with
/// the same verdict and message about different sites never collide.
fn evidence_identity(
  candidate : @dataset.Candidate,
  proposition : String,
  judgment : @dataset.Judgment,
  model : @dataset.ModelRef?,
  details : String,
  subject : @dataset.EvidenceSubject?,
) -> String {
  let out = StringBuilder()
  out.write_string(frame("rille.evidence_id/2"))
  out.write_string(frame(candidate.id().text()))
  out.write_string(frame(proposition))
  out.write_string(frame(judgment.text()))
  out.write_string(
    frame(
      match model {
        Some(model) => model.id()
        None => ""
      },
    ),
  )
  match subject {
    None => out.write_string(frame("no_subject"))
    Some(subject) => {
      out.write_string(frame(subject.scope().text()))
      out.write_string(frame(subject.source_snapshot()))
      out.write_string(frame(subject.target()))
      let sites = subject.sites()
      out.write_string(frame(sites.length().to_string()))
      for site in sites {
        out.write_string(frame(@dataset.subject_site_key(site)))
      }
      match subject.path() {
        None => out.write_string(frame("no_path"))
        Some(path) => {
          out.write_string(
            frame(
              match path.formula() {
                Some(formula) => "formula=" + formula
                None => "unavailable"
              },
            ),
          )
          let provenance = path.provenance()
          out.write_string(frame(provenance.length().to_string()))
          for step in provenance {
            out.write_string(frame(step))
          }
        }
      }
    }
  }
  out.write_string(frame(details))
  out.to_string()
}

///|
fn record_with(
  subject : @dataset.EvidenceSubject?,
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
    evidence_identity(candidate, proposition, judgment, model, details, subject),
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
    subject~,
  )
}

///|
/// The candidate's own exact site that an occurrence anchor names: same
/// declaration, same function, same edge path and, for a site of unknown
/// owner, the same observed occurrence. `None` when the candidate does not
/// list it, which is never resolved by name.
fn candidate_site(
  candidate : @dataset.Candidate,
  anchor : @scan.SiteAnchor,
) -> @dataset.SiteRef? {
  let unresolved = anchor
    .unresolved()
    .map(o => {
      (@dataset.EntryRef::new(entry=o.entry()).serialized_id(), o.node())
    })
  let found = candidate
    .sites()
    .filter(site => {
      site.declaration() == anchor.declaration() &&
      site.unresolved() == unresolved &&
      site.function_name == anchor.site().function.name &&
      site.path == anchor.site().path
    })
    .collect()
  match found {
    [site] => Some(site)
    _ => None
  }
}

///|
/// Every distinct exact site of the candidate, in the candidate's order.
fn distinct_candidate_sites(
  candidate : @dataset.Candidate,
) -> Array[@dataset.SiteRef] {
  let out : Array[@dataset.SiteRef] = []
  for site in candidate.sites() {
    if !out.contains(site) {
      out.push(site)
    }
  }
  out
}

///|
fn all_sites_subject(
  candidate : @dataset.Candidate,
  info : SubjectInfo,
) -> @dataset.EvidenceSubject {
  @dataset.EvidenceSubject::new(
    scope=AllSites,
    sites=distinct_candidate_sites(candidate),
    source_snapshot=info.snapshot,
    target=info.target,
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
  info : SubjectInfo,
) -> Array[@dataset.EvidenceRecord] {
  // Every candidate-wide observation below is about all of the candidate's
  // distinct exact sites.
  let all = Some(all_sites_subject(candidate, info))
  fn record(
    candidate,
    proposition,
    judgment,
    model,
    assumptions,
    verification_method,
    necessary,
    details,
  ) {
    record_with(
      all, candidate, proposition, judgment, model, assumptions, verification_method,
      necessary, details,
    )
  }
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
        "region_compatibility", "same_runtime_value",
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
    records.push(global_predicate_record(candidate, contexts, info))
    records.append(path_records(candidate, contexts, info))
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
  records.push(global_predicate_record(candidate, contexts, info))
  records.append(path_records(candidate, contexts, info))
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
  info : SubjectInfo,
) -> Array[@dataset.EvidenceRecord] {
  let all = Some(all_sites_subject(candidate, info))
  fn record(
    candidate,
    proposition,
    judgment,
    model,
    assumptions,
    verification_method,
    necessary,
    details,
  ) {
    record_with(
      all, candidate, proposition, judgment, model, assumptions, verification_method,
      necessary, details,
    )
  }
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
  let info : SubjectInfo = {
    snapshot: dataset.snapshot().id(),
    target: dataset.snapshot().target(),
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
        repeated_condition_evidence(candidate, contexts, info)
      "structural/similar_branch_shape" | "structural/similar_loop_shape" =>
        shape_evidence(candidate, contexts, info)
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
    anchor: occurrence.anchor(),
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
