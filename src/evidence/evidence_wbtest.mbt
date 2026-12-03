// Evidence ownership and soundness regressions.

///|
fn ev_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn ev_repository(files : Array[(String, String)]) -> @inventory.Repository {
  let packages = [
    @inventory.RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files=files.map(pair => ev_file(pair.0, pair.1)),
      unknown_targets=[],
    ),
  ]
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages~,
  )
}

///|
fn ev_scan(repository : @inventory.Repository) -> @scan.ScanResult raise {
  @scan.scan(
    repository,
    @inventory.Selection::none(),
    profile=@scan.Profile::Structural,
    findings=@scan.FindingScope::Reachable,
    depth=0,
    producer={
      name: "rille",
      version: "0.0.4",
      commit: @graph.Known("abc"),
      module_commit: @graph.Known("def"),
    },
  )
}

///|
fn ev_records(
  candidate : @dataset.Candidate,
  proposition : String,
) -> Array[@dataset.EvidenceRecord] {
  candidate
  .evidence_records()
  .filter(r => r.proposition() == proposition)
  .collect()
}

///|
fn ev_judgment(
  candidate : @dataset.Candidate,
  proposition : String,
) -> String raise {
  let records = ev_records(candidate, proposition)
  if records.length() != 1 {
    fail(
      "expected one " +
      proposition +
      " record, got " +
      records.length().to_string(),
    )
  }
  records[0].judgment().text()
}

///|
test "two findings with equal rule, summary and count keep their own evidence" {
  let source =
    #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {
    #|  if alpha_flag && beta_flag { return 1 }
    #|  if alpha_flag && beta_flag { return 2 }
    #|  0
    #|}
  // Put the two files in different packages.
  let packages = [
    @inventory.RepositoryPackage::new(
      path="a",
      imports=Map([]),
      config_error=None,
      files=[ev_file("src/a/a.mbt", source)],
      unknown_targets=[],
    ),
    @inventory.RepositoryPackage::new(
      path="b",
      imports=Map([]),
      config_error=None,
      files=[ev_file("src/b/b.mbt", source)],
      unknown_targets=[],
    ),
  ]
  let repository = @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages~,
  )
  let scan = ev_scan(repository)
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  let candidates = dataset.candidates().collect()
  assert_eq(candidates.length(), 2)
  assert_eq(candidates[0].summary(), candidates[1].summary())
  assert_eq(
    candidates[0].occurrences().collect().length(),
    candidates[1].occurrences().collect().length(),
  )
  assert_true(candidates[0].id() != candidates[1].id())
  for candidate in candidates {
    let other = if candidate.id() == candidates[0].id() {
      candidates[1].id()
    } else {
      candidates[0].id()
    }
    let records = candidate.evidence_records().collect()
    assert_true(records.length() > 0)
    for record in records {
      assert_eq(record.candidate(), candidate.id())
      assert_true(record.candidate() != other)
      assert_eq(record.dataset(), dataset.dataset_id())
    }
    assert_eq(ev_judgment(candidate, "same_condition_text"), "proven")
  }
}

///|
test "exact spans distinguish identical conditions on one line" {
  let source =
    #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int { let mut current = 0; if alpha_flag && beta_flag && current >= 0 { current = 1 }; if alpha_flag && beta_flag && current >= 0 { return current }; 0 }
  let repository = ev_repository([("src/p/a.mbt", source)])
  let scan = ev_scan(repository)
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  let candidates = dataset.candidates().collect()
  assert_eq(candidates.length(), 1)
  let candidate = candidates[0]
  assert_eq(ev_judgment(candidate, "same_condition_text"), "proven")
  // The intervening assignment changes the reaching definition, but it is not
  // a concrete runtime value difference.
  assert_eq(ev_judgment(candidate, "same_reaching_definition"), "refuted")
  assert_eq(ev_judgment(candidate, "same_runtime_value"), "unknown")
  assert_eq(ev_judgment(candidate, "value_stability"), "unknown")
  assert_eq(candidate.obligation_status().text(), "unknown")
  assert_eq(candidate.transformation_correctness().text(), "unknown")
}

///|
test "shadowing is not treated as the same binding" {
  let source =
    #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {
    #|  if alpha_flag && beta_flag { return 1 }
    #|  if alpha_flag && beta_flag { let alpha_flag = false; if alpha_flag && beta_flag { return 2 } }
    #|  0
    #|}
  let repository = ev_repository([("src/p/a.mbt", source)])
  let scan = ev_scan(repository)
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  let candidate = dataset.candidates().collect()[0]
  assert_eq(ev_judgment(candidate, "same_lexical_bindings"), "refuted")
  assert_eq(ev_judgment(candidate, "same_runtime_value"), "unknown")
}

///|
test "a candidate without a transformation claims no obligation contract" {
  let source =
    #|pub fn f(alpha_flag : Bool, beta_flag : Bool) -> Int {
    #|  if alpha_flag && beta_flag { return 1 }
    #|  if alpha_flag && beta_flag { return 2 }
    #|  0
    #|}
  let repository = ev_repository([("src/p/a.mbt", source)])
  let scan = ev_scan(repository)
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  let candidate = dataset.candidates().collect()[0]
  // The atomic claims may all hold, but without a named transformation there
  // is no obligation contract and therefore no candidate-level proof.
  assert_eq(candidate.obligation_status().text(), "unknown")
  let reason = match candidate.obligation_status() {
    Unknown(reason~) => reason
    _ => ""
  }
  assert_true(reason.contains("no transformation was specified"))
  assert_eq(candidate.transformation(), None)
  assert_eq(candidate.transformation_correctness().text(), "unknown")
  // The proven atomic claim is still recorded and visible.
  let mut proven_atoms = 0
  for record in candidate.evidence_records {
    if record.proposition() == "predicate_equivalence" &&
      record.judgment().text() == "proven" {
      proven_atoms += 1
    }
  }
  assert_eq(proven_atoms, 1)
}

///|
test "same-name declarations in one file keep their own owners and models" {
  // An inherent method and a trait impl, both `T::check`, in one file. The
  // method's parameters are typed immutable Bools, so its repeated condition
  // is a proven predicate equivalence; the impl's carry no written type, so
  // its condition is outside the finite model. They are two candidates, each
  // site owned by its own declaration, and the method's proof is not the
  // impl's.
  let source =
    #|struct T {}
    #|trait Check {
    #|  check(Self, Bool, Bool) -> Int
    #|}
    #|fn T::check(self : T, alpha : Bool, beta : Bool) -> Int {
    #|  if alpha && beta { return 1 }
    #|  if alpha && beta { return 2 }
    #|  0
    #|}
    #|impl Check for T with check(self, alpha, beta) {
    #|  if alpha && beta { return 1 }
    #|  if alpha && beta { return 2 }
    #|  0
    #|}
  let repository = ev_repository([("src/p/a.mbt", source)])
  let scan = ev_scan(repository)
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  let candidates = dataset
    .candidates()
    .filter(c => c.rule().id() == "structural/repeated_condition_text")
    .collect()
  assert_eq(candidates.length(), 2)
  assert_true(candidates[0].id() != candidates[1].id())
  let lines : Array[String] = []
  let models : Array[String] = []
  for candidate in candidates {
    let owners = candidate
      .sites()
      .map(site => {
        match site.declaration() {
          Some(id) => "\{id.kind().name()}@\{id.start_line()}"
          None => "unowned"
        }
      })
      .collect()
    let records = ev_records(candidate, "predicate_equivalence")
    assert_eq(records.length(), 1)
    let record = records[0]
    // Every site of the record's subject is owned by this candidate's
    // declaration.
    match record.subject() {
      Some(subject) =>
        for site in subject.sites() {
          assert_eq(
            site.declaration(),
            candidate.sites().collect()[0].declaration(),
          )
        }
      None => ()
    }
    match record.model() {
      Some(model) => models.push(model.id())
      None => ()
    }
    lines.push("\{owners.join(",")} \{record.judgment().text()}")
  }
  inspect(
    lines.join("\n"),
    content=(
      #|method@5,method@5 proven
      #|impl@10,impl@10 unknown
    ),
  )
  // Only the method has a model of its own; the impl's sites are not decided
  // in it.
  assert_eq(models.length(), 1)
}

///|
test "target-gated same-name functions in one file get their own models" {
  // Two `f` in one file, one per target. The native one repeats a condition
  // over immutable Bool parameters; the other has a different body. The
  // native declaration's model is its own body, never the other's.
  let source =
    #|#cfg(target="native")
    #|fn f(alpha : Bool, beta : Bool) -> Int {
    #|  if alpha && beta { return 1 }
    #|  if alpha && beta { return 2 }
    #|  0
    #|}
    #|#cfg(not(target="native"))
    #|fn f(alpha : Bool, beta : Bool) -> Int {
    #|  if beta { return 3 }
    #|  0
    #|}
  let repository = ev_repository([("src/p/a.mbt", source)])
  let scan = ev_scan(repository)
  let dataset = @dataset.Dataset::build(scan)
  enrich(dataset, scan, repository)
  let candidates = dataset
    .candidates()
    .filter(c => c.rule().id() == "structural/repeated_condition_text")
    .collect()
  assert_eq(candidates.length(), 1)
  let owners = candidates[0]
    .sites()
    .map(site => {
      match site.declaration() {
        Some(id) => "\{id.display_name()}@\{id.start_line()}"
        None => "unowned"
      }
    })
    .collect()
  inspect(owners.join(","), content="f@1,f@1")
  assert_eq(ev_judgment(candidates[0], "predicate_equivalence"), "proven")
}
