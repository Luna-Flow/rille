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
