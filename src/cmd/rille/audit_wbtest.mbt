// The batch driver: one resolver reused for every entry, a per-entry result
// (a failed entry never aborts the rest), and a deterministic
// `rille.audit/1` document.

///|
fn counting_workspace(loads : Ref[Int32]) -> @resolve.Workspace {
  let map : Map[String, @resolve.PackageSource] = {
    "m": {
      path: "m",
      files: [
        {
          path: "a.mbt",
          text: "fn f() -> Int { if true { 1 } else { 2 } }\nfn g() -> Int { if false { 1 } else { 2 } }\n",
        },
      ],
      imports: Map([]),
      unknown_target_files: [],
    },
  }
  {
    module_name: "m",
    target: "native",
    load: (path : String) => {
      loads.val += 1
      map.get(path)
    },
  }
}

///|
fn batch_producer() -> @graph.Producer {
  {
    name: "rille",
    version: "0.0.2",
    commit: Known("abc"),
    module_commit: Known("def"),
  }
}

///|
fn batch_provenance() -> @audit.SourceProvenance {
  @audit.SourceProvenance::new(
    Known("def"),
    Unverified(reason="worktree cleanliness was not checked"),
  )
}

///|
fn entries() -> Array[@audit.BatchEntry] {
  [
    @audit.BatchEntry::new(package_path="", entry="f", depth=0),
    @audit.BatchEntry::new(package_path="", entry="nowhere", depth=0),
    @audit.BatchEntry::new(package_path="", entry="g", depth=0),
  ]
}

///|
// oracle: A (the loader is called once for the whole batch, and the middle
// entry's failure is recorded while the rest still run)
test "the batch reuses one resolver and keeps per-entry results" {
  let loads : Ref[Int32] = { val: 0, }
  let batch = run_audit_batch(
    counting_workspace(loads),
    entries(),
    @audit.RuleSet::empty(),
    batch_producer(),
    batch_provenance(),
  )
  assert_eq(loads.val, 1)
  json_inspect(batch.to_json(), content={
    "schema": "rille.audit/1",
    "producer": {
      "name": "rille",
      "version": "0.0.2",
      "commit": "abc",
      "module_commit": "def",
    },
    "source_provenance": {
      "head": { "commit": "def" },
      "worktree": {
        "kind": "unverified",
        "reason": "worktree cleanliness was not checked",
      },
    },
    "module": "m",
    "target": "native",
    "entries": [
      { "package": "", "entry": "f", "depth": 0, "result": "ok", "rules": [] },
      {
        "package": "",
        "entry": "nowhere",
        "depth": 0,
        "result": "error",
        "error": "no definition of `nowhere` in m",
      },
      { "package": "", "entry": "g", "depth": 0, "result": "ok", "rules": [] },
    ],
  })
}

///|
// oracle: A (a second build over the same inputs gives the same bytes)
test "the audit document is deterministic" {
  let loads1 : Ref[Int32] = { val: 0, }
  let loads2 : Ref[Int32] = { val: 0, }
  let a = run_audit_batch(
    counting_workspace(loads1),
    entries(),
    @audit.RuleSet::empty(),
    batch_producer(),
    batch_provenance(),
  )
  let b = run_audit_batch(
    counting_workspace(loads2),
    entries(),
    @audit.RuleSet::empty(),
    batch_producer(),
    batch_provenance(),
  )
  assert_eq(a.to_json().stringify(indent=2), b.to_json().stringify(indent=2))
}
