// R2-1: the global predicate quantifier over exact sites, its structured
// subjects and models, and the local path records of each exact site.

///|
/// The candidates of `source` with the exact occurrence contexts `enrich`
/// computes for them, so the quantifier can be exercised on real contexts.
fn scoped_contexts(
  source : String,
) -> Array[(@dataset.Candidate, Array[Context])] raise {
  let repository = @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files=[prop_file("src/p/a.mbt", source)],
        unknown_targets=[],
      ),
    ],
  )
  let scan = @scan.scan(
    repository,
    @inventory.Selection::none(),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.5-test",
      commit: @graph.Known("abc"),
      module_commit: @graph.Known("def"),
    },
  )
  let dataset = @dataset.Dataset::build(scan)
  let index = @semantic.SemanticIndex::build(
    repository,
    dataset.inventory().declaration_list(),
    snapshot_id=dataset.snapshot().id(),
  )
  let entry_by_id : Map[@scan.EntryId, @scan.ScannedEntry] = Map([])
  for entry in scan.entries() {
    entry_by_id[entry.id()] = entry
  }
  let findings : Map[@scan.FindingKey, @scan.ScanFinding] = Map([])
  for finding in scan.findings() {
    findings[finding.key()] = finding
  }
  let out : Array[(@dataset.Candidate, Array[Context])] = []
  for candidate in dataset.candidates() {
    if candidate.rule().id() != "structural/repeated_condition_text" {
      continue
    }
    match dataset.finding_key(candidate.id()) {
      Some(key) =>
        match findings.get(key) {
          Some(finding) =>
            out.push(
              (
                candidate,
                finding
                .occurrences()
                .map(o => context_of(entry_by_id, index, o))
                .collect(),
              ),
            )
          None => ()
        }
      None => ()
    }
  }
  out
}

///|
/// The contexts of the one candidate whose condition text is `text`.
fn scoped_by_text(
  all : Array[(@dataset.Candidate, Array[Context])],
  text : String,
) -> Array[Context] raise {
  for pair in all {
    if pair.1.length() > 0 && pair.1[0].normalized == text {
      return pair.1
    }
  }
  fail("no candidate for `" + text + "`")
}

///|
/// Every ordering of `items`.
fn permutations(items : Array[Context]) -> Array[Array[Context]] {
  if items.length() <= 1 {
    return [items.copy()]
  }
  let out : Array[Array[Context]] = []
  for i in 0..<items.length() {
    let rest = items.copy()
    let head = rest.remove(i)
    for tail in permutations(rest) {
      let next = [head]
      next.append(tail)
      out.push(next)
    }
  }
  out
}

///|
fn pair_key(result : PredicateResult) -> Array[String] {
  match result.pair {
    Some((a, b)) => {
      let keys = [predicate_anchor_text(a), predicate_anchor_text(b)]
      keys.sort()
      keys
    }
    None => []
  }
}

///|
// Two functions, so two different exact models: `f` agrees on its pair and
// `g` disagrees on its pair. `f` and `g` are the same shape over different
// declarations.
let two_models : String =
  #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {
  #|  if alpha_flag && beta_flag { return 1 }
  #|  if alpha_flag && beta_flag { return 2 }
  #|  0
  #|}
  #|pub fn g(alpha_flag : Bool, beta_flag : Bool) -> Int {
  #|  if beta_flag {
  #|    let local_value = alpha_flag
  #|    if local_value { return 1 }
  #|  }
  #|  if !beta_flag {
  #|    let local_value = beta_flag
  #|    if local_value { return 2 }
  #|  }
  #|  0
  #|}

///|
// oracle: A
test "an incompatible model does not hide a same-model refutation, in any order" {
  let all = scoped_contexts(two_models)
  let f = scoped_by_text(all, "alpha_flag && beta_flag")
  let g = scoped_by_text(all, "local_value")
  assert_eq(f.length(), 2)
  assert_eq(g.length(), 2)
  // One site of `f` (another model) followed by the refuting pair of `g`.
  let mixed = [f[0], g[0], g[1]]
  let mut checked = 0
  let expected_model = match g[0].model {
    Some(model) => model.domain_model().unwrap().identity_text()
    None => fail("no model for g")
  }
  let expected_pair = {
    let keys = [
      predicate_anchor_text(g[0].anchor),
      predicate_anchor_text(g[1].anchor),
    ]
    keys.sort()
    keys
  }
  for order in permutations(mixed) {
    let result = global_predicate(order)
    assert_eq(result.judgment.text(), "refuted")
    // The counterexample belongs to g's model and g's exact pair, not to the
    // first model the candidate happened to list.
    assert_eq(result.model.unwrap().id(), expected_model)
    assert_eq(pair_key(result), expected_pair)
    match result.judgment {
      Refuted(counterexample~, ..) => assert_true(counterexample.length() > 0)
      _ => fail("expected a counterexample")
    }
    checked += 1
  }
  assert_eq(checked, 6)
}

///|
// oracle: A
test "incompatible models alone, or one site twice, are unknown" {
  let all = scoped_contexts(two_models)
  let f = scoped_by_text(all, "alpha_flag && beta_flag")
  let g = scoped_by_text(all, "local_value")
  // Two exact sites in two different models: no compatible comparison.
  for order in permutations([f[0], g[0]]) {
    assert_eq(global_predicate(order).judgment.text(), "unknown")
  }
  // One exact site reached twice (for instance through two roots) is one
  // site: a universal over one site proves nothing.
  for order in permutations([f[0], f[0]]) {
    let result = global_predicate(order)
    assert_eq(result.judgment.text(), "unknown")
    assert_true(result.details.contains("fewer than two distinct"))
  }
  // The full candidate is proven, whatever the order.
  for order in permutations([f[0], f[1], f[0]]) {
    assert_eq(global_predicate(order).judgment.text(), "proven")
  }
}

///|
// oracle: A
test "a missing context does not suppress a supported-pair refutation" {
  let all = scoped_contexts(two_models)
  let g = scoped_by_text(all, "local_value")
  let missing : Context = {
    anchor: g[0].anchor,
    normalized: "",
    span: g[0].span,
    fact: None,
    model: None,
    region_kind: None,
    error: Some("synthetic missing context"),
  }
  for order in permutations([missing, g[0], g[1]]) {
    let result = global_predicate(order)
    assert_eq(result.judgment.text(), "refuted")
  }
  // Without a refuting pair, the same missing context blocks a proof: the
  // anchor has one supported and one unsupported observation.
  let f = scoped_by_text(all, "alpha_flag && beta_flag")
  let blocked : Context = { ..missing, anchor: f[0].anchor, span: f[0].span, }
  for order in permutations([blocked, f[0], f[1]]) {
    assert_eq(global_predicate(order).judgment.text(), "unknown")
  }
}

///|
// oracle: A
test "three equal supported sites are proven over exactly all three sites" {
  let (dataset, _) = prop_dataset(
    (
      #|pub fn f(alpha_flag : Bool, branch_one : Bool, branch_two : Bool) -> Int {
      #|  let mut total = 0
      #|  if branch_one {
      #|    let local_value = alpha_flag
      #|    if local_value { total += 1 }
      #|  }
      #|  if branch_two {
      #|    let local_value = alpha_flag
      #|    if local_value { total += 2 }
      #|  }
      #|  let local_value = alpha_flag
      #|  if local_value { total += 4 }
      #|  total
      #|}
    ),
  )
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  let sites = candidate.sites().collect()
  assert_eq(sites.length(), 3)
  let records = candidate
    .evidence_records()
    .filter(r => r.proposition() == "predicate_equivalence")
    .collect()
  assert_eq(records.length(), 1)
  let record = records[0]
  assert_eq(record.judgment().text(), "proven")
  let subject = record.subject().unwrap()
  assert_eq(subject.scope(), AllSites)
  assert_eq(subject.sites(), sites)
  assert_eq(subject.source_snapshot(), dataset.snapshot().id())
  assert_eq(subject.target(), "native")
  assert_true(subject.path() is None)
  // The proof names the model it was decided in.
  assert_true(record.model() is Some(_))
  // No transformation is ever certified by an atomic fact.
  assert_eq(candidate.transformation_correctness().text(), "unknown")
}

///|
// oracle: A
test "a refutation names its exact pair and model, a proof never a subset" {
  let (dataset, _) = prop_dataset(
    (
      #|fn opaque_value(x : Bool) -> Bool { !x }
      #|pub fn f(alpha_flag : Bool, branch_one : Bool, branch_two : Bool) -> Int {
      #|  let mut total = 0
      #|  if branch_one {
      #|    let local_value = alpha_flag
      #|    if local_value { total += 1 }
      #|  }
      #|  if branch_two {
      #|    let local_value = !alpha_flag
      #|    if local_value { total += 2 }
      #|  }
      #|  let local_value = opaque_value(alpha_flag)
      #|  if local_value { total += 4 }
      #|  total
      #|}
    ),
  )
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  let sites = candidate.sites().collect()
  let record = candidate
    .evidence_records()
    .filter(r => r.proposition() == "predicate_equivalence")
    .collect()[0]
  assert_eq(record.judgment().text(), "refuted")
  let subject = record.subject().unwrap()
  assert_eq(subject.scope(), SitePair)
  let pair = subject.sites()
  assert_eq(pair.length(), 2)
  // The two supported sites, never the unsupported third.
  assert_true(pair.iter().all(site => sites.contains(site)))
  assert_true(pair[0] != pair[1])
  assert_true(!pair.contains(sites[2]))
  assert_true(record.model() is Some(_))
}

///|
// oracle: A
test "each exact site has its own path records with distinct identities" {
  let (dataset, _) = prop_dataset(
    (
      #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {
      #|  let mut n = 0
      #|  if alpha_flag {
      #|    if alpha_flag || beta_flag { n = 1 }
      #|  }
      #|  if beta_flag {
      #|    if alpha_flag || beta_flag { n = 2 }
      #|  }
      #|  n
      #|}
    ),
  )
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  let sites = candidate.sites().collect()
  assert_eq(sites.length(), 2)
  let implies = candidate
    .evidence_records()
    .filter(r => r.proposition() == "path_implies_condition")
    .collect()
  assert_eq(implies.length(), 2)
  // Both sites' paths imply the condition: same proposition, same verdict.
  for record in implies {
    assert_eq(record.judgment().text(), "proven")
    let subject = record.subject().unwrap()
    assert_eq(subject.scope(), ExactSite)
    assert_eq(subject.sites().length(), 1)
    let path = subject.path().unwrap()
    assert_true(path.formula() is Some(_))
    // The decision that reaches the site is the last provenance step: the
    // enclosing `if` taken positively. The second site's path starts with
    // the join of the first `if`'s two branches.
    let steps = path.provenance()
    assert_true(steps.length() >= 2)
    assert_true(steps[steps.length() - 1].has_suffix(":+"))
  }
  let first = implies.filter(r => {
    r.subject().unwrap().path().unwrap().provenance()[0] == "root"
  })
  assert_eq(first.length(), 1)
  // ...but they are about different exact sites and never collide.
  assert_true(
    implies[0].subject().unwrap().sites() !=
    implies[1].subject().unwrap().sites(),
  )
  assert_true(implies[0].id() != implies[1].id())
  // Every record of the candidate has a distinct identity.
  let ids = candidate.evidence_records().map(r => r.id().text()).collect()
  for i in 0..<ids.length() {
    for j in (i + 1)..<ids.length() {
      assert_true(ids[i] != ids[j])
    }
  }
  // A global predicate proof needs no path fact, and a path fact is never
  // a global one: the global record stays all_sites.
  let global = candidate
    .evidence_records()
    .filter(r => r.proposition() == "predicate_equivalence")
    .collect()[0]
  assert_eq(global.subject().unwrap().scope(), AllSites)
}

///|
// oracle: A
test "an unreachable inner site stores unsat proven and two unknown implications" {
  let (dataset, _) = prop_dataset(
    (
      #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {
      #|  let mut n = 0
      #|  if alpha_flag {
      #|    if !alpha_flag {
      #|      if beta_flag { n = 1 }
      #|    }
      #|  }
      #|  if beta_flag { n = 2 }
      #|  n
      #|}
    ),
  )
  let candidate = prop_by_rule(dataset, "structural/repeated_condition_text")
  let by = (proposition : String) => {
    candidate
    .evidence_records()
    .filter(r => r.proposition() == proposition)
    .collect()
  }
  let unsat = by("path_unsatisfiable")
  assert_eq(unsat.length(), 2)
  let judgments = unsat.map(r => r.judgment().text())
  judgments.sort()
  assert_eq(judgments, ["proven", "refuted"])
  for proposition in ["path_implies_condition", "path_implies_negation"] {
    let records = by(proposition)
    let vacuous = records.filter(r => {
      r.judgment().reason() == "unreachable_path"
    })
    assert_eq(vacuous.length(), 1)
    assert_eq(vacuous[0].judgment().text(), "unknown")
  }
}

///|
// oracle: B
test "evidence identity frames every field, so delimiters cannot collide" {
  let (dataset, _) = prop_dataset(
    prop_source(
      "  if alpha_flag && beta_flag { return 1 }\n  if alpha_flag && beta_flag { return 2 }\n",
    ),
  )
  let candidate = prop_candidate(dataset)
  // `a|b` + `c` and `a` + `b|c` would encode the same with a bare delimiter.
  let left = evidence_identity(
    candidate,
    "a|b",
    Unknown(reason="r"),
    None,
    "c",
    None,
  )
  let right = evidence_identity(
    candidate,
    "a",
    Unknown(reason="r"),
    None,
    "b|c",
    None,
  )
  assert_true(left != right)
  // The scope is part of the identity.
  let site = candidate.sites().collect()[0]
  let one = @dataset.EvidenceSubject::new(
    scope=ExactSite,
    sites=[site],
    source_snapshot="s",
    target="native",
    path=Some(@dataset.PathSubject::new(formula=None, provenance=[])),
  )
  let all = @dataset.EvidenceSubject::new(
    scope=AllSites,
    sites=[site],
    source_snapshot="s",
    target="native",
  )
  assert_true(
    evidence_identity(candidate, "p", Unknown(reason="r"), None, "d", Some(one)) !=
    evidence_identity(candidate, "p", Unknown(reason="r"), None, "d", Some(all)),
  )
}
