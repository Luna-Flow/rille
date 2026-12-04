// Sites of unknown owner. Such a site keeps the occurrence it was observed at,
// so two of them are never one site, one candidate or one subject site
// because their function and path are equal. Owned sites, and every
// candidate identity built from them, are unchanged.

///|
fn us_site(unresolved : (String, String)?) -> SiteRef {
  SiteRef::new(
    function_package="p",
    function_name="T::f",
    path="body0",
    declaration=None,
    unresolved?,
  )
}

///|
test "unknown-owner sites of two occurrences are two candidate identities" {
  let rule = RuleConfig::new(id="structural/a", version="1")
  let a = candidate_digest(
    "snap",
    rule,
    [us_site(Some(("entry-a", "n0")))],
    "s",
  )
  let b = candidate_digest(
    "snap",
    rule,
    [us_site(Some(("entry-b", "n0")))],
    "s",
  )
  let c = candidate_digest(
    "snap",
    rule,
    [us_site(Some(("entry-a", "n1")))],
    "s",
  )
  assert_true(a != b)
  assert_true(a != c)
  assert_true(
    us_site(Some(("entry-a", "n0"))) != us_site(Some(("entry-b", "n0"))),
  )
  assert_true(
    subject_site_key(us_site(Some(("entry-a", "n0")))) !=
    subject_site_key(us_site(Some(("entry-b", "n0")))),
  )
}

///|
test "a site without an unresolved occurrence keeps its earlier identity" {
  // The encoding before the field existed, written out: owned candidates and
  // candidates of earlier datasets keep their ids.
  let rule = RuleConfig::new(id="structural/a", version="1")
  let site = us_site(None)
  let legacy = @inventory.digest_text(
    identity_list("candidate/v2", [
      identity_atom("snap"),
      identity_atom(rule.id),
      identity_atom(rule.version),
      identity_atom("s"),
      identity_list("sites", [
        identity_list("site/v1", [
          identity_atom("p"),
          identity_atom("T::f"),
          identity_atom("body0"),
          identity_list("site-declaration/v1", [identity_atom("none")]),
        ]),
      ]),
    ]),
  )
  assert_eq(candidate_digest("snap", rule, [site], "s"), legacy)
  // Its JSON has no extra field.
  assert_false(site_json(site).stringify().contains("unresolved_occurrence"))
  inspect(
    site_json(us_site(Some(("entry-a", "n0"))))
    .stringify()
    .contains(
      "\"unresolved_occurrence\":{\"entry_id\":\"entry-a\",\"node\":\"n0\"}",
    ),
    content="true",
  )
}

///|
/// Rewrites the first candidate: each occurrence's site loses its owner and
/// names an unresolved occurrence, `name(entry, node)` of that occurrence;
/// the candidate's sites become those occurrence sites.
fn us_unresolve(
  files : Map[String, String],
  name : (String, String) -> (String, String),
) -> Unit raise {
  let lines = parse_jsonl(files.get("candidates.jsonl").unwrap_or(""))
  let first = mv_object(lines[0])
  let occurrences = match first.get("occurrences") {
    Some(Json::Array(items)) => items
    _ => []
  }
  let sites : Array[Json] = []
  let rebuilt : Array[Json] = []
  for o in occurrences {
    let om = mv_object(o)
    let entry = match json_field(o, "entry") {
      Some(e) =>
        match json_field(e, "entry_id") {
          Some(Json::String(value)) => value
          _ => ""
        }
      None => ""
    }
    let node = mv_text(om, "node")
    let sm : Map[String, Json] = Map([])
    for key, value in mv_object(om.get("site").unwrap_or(Json::null())) {
      sm[key] = value
    }
    sm["declaration"] = Json::null()
    sm["unresolved_occurrence"] = unresolved_json(name(entry, node))
    let site = Json::object(sm)
    om["site"] = site
    rebuilt.push(Json::object(om))
    if !sites.contains(site) {
      sites.push(site)
    }
  }
  let copy : Map[String, Json] = Map([])
  for key, value in first {
    copy[key] = value
  }
  copy["sites"] = Json::array(sites)
  copy["occurrences"] = Json::array(rebuilt)
  lines[0] = Json::object(copy)
  files["candidates.jsonl"] = lines.map(l => l.stringify()).join("\n") + "\n"
  mv_refresh(files)
}

///|
test "unknown-owner sites naming their own occurrences satisfy the relation" {
  let files = mv_files(mv_dataset())
  us_unresolve(files, (entry, node) => (entry, node))
  let errors = mv_errors(files)
  assert_false(mv_contains(errors, "unresolved"), msg=errors.join("\n"))
  assert_false(mv_contains(errors, "not one of its sites"))
  assert_false(mv_contains(errors, "a site with no occurrence"))
}

///|
test "an unknown-owner site naming another occurrence is rejected" {
  let files = mv_files(mv_dataset())
  us_unresolve(files, (entry, node) => (entry, node + "-elsewhere"))
  assert_true(
    mv_contains(
      mv_errors(files),
      "has an unresolved site that names another occurrence",
    ),
  )
}

///|
test "an owned site naming an unresolved occurrence is rejected" {
  let files = mv_files(mv_dataset())
  mv_change_sites(files, sites => {
    sites.map(site => {
      let m : Map[String, Json] = Map([])
      for key, value in mv_object(site) {
        m[key] = value
      }
      m["unresolved_occurrence"] = unresolved_json(("entry-a", "n0"))
      Json::object(m)
    })
  })
  assert_true(
    mv_contains(
      mv_errors(files),
      "has an owned site that names an unresolved occurrence",
    ),
  )
}

///|
test "a malformed unresolved occurrence is rejected" {
  let files = mv_files(mv_dataset())
  mv_change_sites(files, sites => {
    sites.map(site => {
      let m : Map[String, Json] = Map([])
      for key, value in mv_object(site) {
        m[key] = value
      }
      m["unresolved_occurrence"] = Json::string("entry-a/n0")
      Json::object(m)
    })
  })
  assert_true(
    mv_contains(mv_errors(files), "has a malformed unresolved occurrence"),
  )
}

///|
/// The validation fixture with one evidence record, carrying a typed subject
/// over every site, attached to its first candidate.
fn us_dataset_with_subject() -> (Dataset, String) raise {
  let dataset = mv_dataset()
  let candidate = dataset.candidates().collect()[0]
  let subject = EvidenceSubject::new(
    scope=AllSites,
    sites=candidate.sites().collect(),
    source_snapshot=dataset.snapshot().id(),
    target="native",
  )
  let record = EvidenceRecord::new(
    id=EvidenceId::new(candidate=candidate.id().text(), digest="unresolved"),
    candidate=candidate.id(),
    proposition="same_condition_text",
    judgment=Unknown(reason="r"),
    model=None,
    assumptions=[],
    verification_method="m",
    necessary=false,
    details="r",
    subject=Some(subject),
  )
  dataset.attach_evidence(candidate.id(), [record])
  (dataset, candidate.id().text())
}

///|
/// Gives every site of the first candidate a present but malformed
/// `unresolved_occurrence`, then re-seals the manifest, so only the field's
/// own decoding can reject it.
fn us_malformed(files : Map[String, String]) -> Unit raise {
  mv_change_sites(files, sites => {
    sites.map(site => {
      let m : Map[String, Json] = Map([])
      for key, value in mv_object(site) {
        m[key] = value
      }
      m["unresolved_occurrence"] = Json::object(
        Map([("entry_id", Json::number(1.0)), ("node", Json::string("n"))]),
      )
      Json::object(m)
    })
  })
}

///|
fn us_io(files : Map[String, String]) -> QueryIo {
  QueryIo::new(loader=path => {
    match files.get(path) {
      Some(text) => text
      None => raise InvalidJson(message="no file \{path}")
    }
  })
}

///|
fn us_refusal(f : () -> Unit raise DatasetError) -> String {
  try f() catch {
    e => "\{e}"
  } noraise {
    _ => "accepted"
  }
}

///|
test "a re-sealed dataset with a malformed unresolved occurrence is refused" {
  let (dataset, id) = us_dataset_with_subject()
  let files = mv_files(dataset)
  // The well-formed dataset is readable by every consumer below.
  let view = mv_view(files)
  assert_eq(
    us_refusal(() => ignore(view.candidate_evidence(id~, io=us_io(files)))),
    "accepted",
  )
  us_malformed(files)
  let view = mv_view(files)
  // Full validation.
  assert_true(
    mv_contains(mv_errors(files), "has a malformed unresolved occurrence"),
  )
  // Compact findings.
  let compact = us_refusal(() => {
    ignore(
      view.findings_compact(
        filter=FindingFilter::none(),
        limit=10,
        cursor=None,
        max_output_bytes=None,
        with_evidence=false,
        io=us_io(files),
      ),
    )
  })
  assert_true(compact.contains("malformed unresolved occurrence"), msg=compact)
  // Grouped findings.
  let groups = us_refusal(() => {
    ignore(
      view.finding_groups(filter=FindingFilter::none(), max_output_bytes=None),
    )
  })
  assert_true(groups.contains("malformed unresolved occurrence"), msg=groups)
  // Evidence reading: the subject is checked against the candidate's sites.
  let evidence = us_refusal(() => {
    ignore(view.candidate_evidence(id~, io=us_io(files)))
  })
  assert_true(
    evidence.contains("malformed unresolved occurrence"),
    msg=evidence,
  )
}

///|
test "a historical site without the field stays readable everywhere" {
  // The fixture's sites are all owned and carry no field, as every dataset
  // before the field did: validation, compact, groups and evidence read it.
  let (dataset, id) = us_dataset_with_subject()
  let files = mv_files(dataset)
  assert_false(
    files
    .get("candidates.jsonl")
    .unwrap_or("")
    .contains("unresolved_occurrence"),
  )
  let view = mv_view(files)
  assert_false(mv_contains(mv_errors(files), "unresolved"))
  let read = us_refusal(() => {
    ignore(
      view.findings_compact(
        filter=FindingFilter::none(),
        limit=10,
        cursor=None,
        max_output_bytes=None,
        with_evidence=true,
        io=us_io(files),
      ),
    )
    ignore(
      view.finding_groups(filter=FindingFilter::none(), max_output_bytes=None),
    )
    ignore(view.candidate_evidence(id~, io=us_io(files)))
  })
  assert_eq(read, "accepted")
}

///|
/// Gives every site of the first candidate a well-formed unresolved
/// occurrence while it keeps its owner, then re-seals the manifest.
fn us_owned_with_unresolved(files : Map[String, String]) -> Unit raise {
  mv_change_sites(files, sites => {
    sites.map(site => {
      let m : Map[String, Json] = Map([])
      for key, value in mv_object(site) {
        m[key] = value
      }
      m["unresolved_occurrence"] = unresolved_json(("entry-a", "n0"))
      Json::object(m)
    })
  })
}

///|
test "well-formed but contradicted unresolved occurrences are refused by every reader" {
  let cases : Array[(String, (Map[String, String]) -> Unit raise, String)] = [
    (
      "owned site", us_owned_with_unresolved, "has an owned site that names an unresolved occurrence",
    ),
    (
      "another occurrence",
      files => {
        us_unresolve(files, (entry, node) => (entry, node + "-elsewhere"))
      },
      "has an unresolved site that names another occurrence",
    ),
  ]
  for case in cases {
    let (name, corrupt, message) = case
    let (dataset, id) = us_dataset_with_subject()
    let files = mv_files(dataset)
    corrupt(files)
    let view = mv_view(files)
    // Full validation.
    assert_true(mv_contains(mv_errors(files), message), msg=name)
    // Compact findings.
    let compact = us_refusal(() => {
      ignore(
        view.findings_compact(
          filter=FindingFilter::none(),
          limit=10,
          cursor=None,
          max_output_bytes=None,
          with_evidence=false,
          io=us_io(files),
        ),
      )
    })
    assert_true(compact.contains(message), msg="\{name}: \{compact}")
    // Grouped findings.
    let groups = us_refusal(() => {
      ignore(
        view.finding_groups(filter=FindingFilter::none(), max_output_bytes=None),
      )
    })
    assert_true(groups.contains(message), msg="\{name}: \{groups}")
    // Evidence reading.
    let evidence = us_refusal(() => {
      ignore(view.candidate_evidence(id~, io=us_io(files)))
    })
    assert_true(evidence.contains(message), msg="\{name}: \{evidence}")
  }
}

///|
test "the obligation planner's evidence set checks site relations without typed evidence" {
  // The fixture's candidates carry no typed evidence subject, so evidence
  // reading alone never looks at the candidate's sites; the set the
  // obligation planner reads must check them itself.
  let dataset = mv_dataset()
  let files = mv_files(dataset)
  let id = dataset.candidates().collect()[0].id().text()
  let records = mv_view(files).candidate_evidence(id~, io=us_io(files))
  assert_true(records.iter().all(r => r.subject() is None))
  // A historical site without the field is read.
  let view = mv_view(files)
  assert_eq(
    us_refusal(() => ignore(view.evidence_set(id~, io=us_io(files)))),
    "accepted",
  )
  let cases : Array[(String, (Map[String, String]) -> Unit raise, String)] = [
    ("malformed", us_malformed, "has a malformed unresolved occurrence"),
    (
      "owned site", us_owned_with_unresolved, "has an owned site that names an unresolved occurrence",
    ),
    (
      "another occurrence",
      files => {
        us_unresolve(files, (entry, node) => (entry, node + "-elsewhere"))
      },
      "has an unresolved site that names another occurrence",
    ),
  ]
  for case in cases {
    let (name, corrupt, message) = case
    let files = mv_files(mv_dataset())
    corrupt(files)
    let view = mv_view(files)
    let refused = us_refusal(() => {
      ignore(view.evidence_set(id~, io=us_io(files)))
    })
    assert_true(refused.contains(message), msg="\{name}: \{refused}")
  }
}
