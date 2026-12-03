// The typed evidence subject is decoded strictly: a record from an older
// dataset has none and stays an observation; a present subject must name only
// the owning candidate's sites, in this snapshot and target.

///|
fn sw_declaration(name : String) -> @inventory.DeclarationId {
  @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a b:c.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name~,
    start_line=1,
    start_col=0,
  )
}

///|
fn sw_site(path : String) -> SiteRef {
  SiteRef::new(
    function_package="p",
    function_name="f",
    path~,
    declaration=Some(sw_declaration("f")),
  )
}

///|
fn sw_candidate(sites : Array[SiteRef]) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::string("cand-x")
  m["sites"] = Json::array(sites.map(site_json))
  Json::object(m)
}

///|
fn sw_record(subject : EvidenceSubject?) -> Json {
  let record = EvidenceRecord::new(
    id=EvidenceId::new(candidate="cand-x", digest="d"),
    candidate=CandidateId::{ snapshot: "s", digest: "x", },
    proposition="path_unsatisfiable",
    judgment=Unknown(reason="r"),
    model=None,
    assumptions=[],
    verification_method="m",
    necessary=false,
    details="r",
    subject~,
  )
  record.to_json()
}

///|
fn sw_decode(
  record : Json,
  candidate : Json,
) -> Result[EvidenceSubject?, String] {
  decode_evidence_subject(
    record,
    candidate,
    source_snapshot="snap",
    target="native",
    what="test",
  )
}

///|
fn sw_with(record : Json, edit : (Map[String, Json]) -> Unit) -> Json {
  match record {
    Json::Object(map) => {
      let copy : Map[String, Json] = Map([])
      for k, v in map {
        copy[k] = v
      }
      match copy.get("subject") {
        Some(Json::Object(subject)) => {
          let inner : Map[String, Json] = Map([])
          for k, v in subject {
            inner[k] = v
          }
          edit(inner)
          copy["subject"] = Json::object(inner)
        }
        _ => ()
      }
      Json::object(copy)
    }
    other => other
  }
}

///|
// oracle: A
test "a record without a subject is an older observation, not an error" {
  let candidate = sw_candidate([sw_site("if0"), sw_site("if1")])
  let record = sw_record(None)
  assert_true(record.stringify().contains("\"subject\"") == false)
  assert_eq(sw_decode(record, candidate), Ok(None))
}

///|
// oracle: A
test "exact, pair and all-site subjects round-trip with spaces and colons" {
  let a = sw_site("if0")
  let b = sw_site("if1")
  let candidate = sw_candidate([a, b])
  let exact = EvidenceSubject::new(
    scope=ExactSite,
    sites=[b],
    source_snapshot="snap",
    target="native",
    path=Some(
      PathSubject::new(formula=Some("(true && a#0)"), provenance=[
        "root", "c0@2:3:+",
      ]),
    ),
  )
  assert_eq(sw_decode(sw_record(Some(exact)), candidate), Ok(Some(exact)))
  let pair = EvidenceSubject::new(
    scope=SitePair,
    sites=[a, b],
    source_snapshot="snap",
    target="native",
  )
  assert_eq(sw_decode(sw_record(Some(pair)), candidate), Ok(Some(pair)))
  let all = EvidenceSubject::new(
    scope=AllSites,
    sites=[a, b],
    source_snapshot="snap",
    target="native",
  )
  assert_eq(sw_decode(sw_record(Some(all)), candidate), Ok(Some(all)))
}

///|
// oracle: A
test "foreign, partial, duplicated or rebound subjects are rejected" {
  let a = sw_site("if0")
  let b = sw_site("if1")
  let foreign = sw_site("if9")
  let candidate = sw_candidate([a, b])
  let expect_error = (subject : EvidenceSubject, needle : String) => {
    match sw_decode(sw_record(Some(subject)), candidate) {
      Err(message) => message.contains(needle)
      Ok(_) => false
    }
  }
  let path = Some(PathSubject::new(formula=None, provenance=[]))
  // A site of another candidate.
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=ExactSite,
        sites=[foreign],
        source_snapshot="snap",
        target="native",
        path~,
      ),
      "not one of the candidate's",
    ),
  )
  // all_sites that omits a site: a supported subset is not the universal.
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=AllSites,
        sites=[a],
        source_snapshot="snap",
        target="native",
      ),
      "does not list every site",
    ),
  )
  // A pair that names one site twice.
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=SitePair,
        sites=[a, a],
        source_snapshot="snap",
        target="native",
      ),
      "names one site twice",
    ),
  )
  // Another snapshot or target.
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=SitePair,
        sites=[a, b],
        source_snapshot="other",
        target="native",
      ),
      "another source snapshot",
    ),
  )
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=SitePair,
        sites=[a, b],
        source_snapshot="snap",
        target="js",
      ),
      "another target",
    ),
  )
  // An exact-site subject without its path, and a path on a pair.
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=ExactSite,
        sites=[a],
        source_snapshot="snap",
        target="native",
      ),
      "has no path",
    ),
  )
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=SitePair,
        sites=[a, b],
        source_snapshot="snap",
        target="native",
        path~,
      ),
      "not exact_site",
    ),
  )
  // A known formula without provenance.
  assert_true(
    expect_error(
      EvidenceSubject::new(
        scope=ExactSite,
        sites=[a],
        source_snapshot="snap",
        target="native",
        path=Some(PathSubject::new(formula=Some("true"), provenance=[])),
      ),
      "disagree",
    ),
  )
}

///|
// oracle: A
test "a malformed subject schema, scope or declaration is rejected" {
  let a = sw_site("if0")
  let candidate = sw_candidate([a])
  let good = sw_record(
    Some(
      EvidenceSubject::new(
        scope=AllSites,
        sites=[a],
        source_snapshot="snap",
        target="native",
      ),
    ),
  )
  assert_true(sw_decode(good, candidate) is Ok(Some(_)))
  let bad_schema = sw_with(good, m => {
    m["schema"] = Json::string("rille.evidence_subject/9")
  })
  assert_true(sw_decode(bad_schema, candidate) is Err(_))
  let bad_scope = sw_with(good, m => m["scope"] = Json::string("all"))
  assert_true(sw_decode(bad_scope, candidate) is Err(_))
  let bad_site = sw_with(good, m => {
    let site : Map[String, Json] = Map([])
    site["site"] = Json::string(a.text())
    site["package"] = Json::string("p")
    site["function"] = Json::string("f")
    site["path"] = Json::string("if0")
    // A display text is not the structured, round-tripping identity.
    site["declaration"] = Json::string(sw_declaration("f").canonical())
    m["sites"] = Json::array([Json::object(site)])
  })
  assert_true(sw_decode(bad_site, candidate) is Err(_))
  let not_object = match good {
    Json::Object(map) => {
      let copy : Map[String, Json] = Map([])
      for k, v in map {
        copy[k] = v
      }
      copy["subject"] = Json::string("all_sites")
      Json::object(copy)
    }
    other => other
  }
  assert_true(sw_decode(not_object, candidate) is Err(_))
}
