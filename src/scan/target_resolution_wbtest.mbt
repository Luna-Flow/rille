// Target selection in call resolution: the resolver indexes a definition for
// a target exactly when the inventory includes it for that target, both
// deciding by `@syntax.TargetGate::holds`. A definition whose `#cfg`
// excludes the target is never resolved, expanded or suggested; one whose
// condition is not understood is kept and stays marked unknown. Fixtures with
// two definitions of one name for one target would be rejected by the
// compiler and are marked "parser-only". Every expected value is written by
// hand from the fixture text.

///|
fn target_repository(
  target : String,
  files : Array[@inventory.RepositoryFile],
  unknown_targets~ : Array[String] = [],
) -> @inventory.Repository {
  @inventory.Repository::new(module_name="m", source_dir="src", target~, packages=[
    @inventory.RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files~,
      unknown_targets~,
    ),
  ])
}

///|
fn target_scan(repository : @inventory.Repository) -> ScanResult raise {
  scan(
    repository,
    @inventory.Selection::none(),
    profile=Profile::Structural,
    findings=FindingScope::Reachable,
    depth=1,
    producer={
      name: "rille",
      version: "0.0.4-test",
      commit: @graph.Known("build-a"),
      module_commit: @graph.Known("module-a"),
    },
  )
}

///|
fn target_choice_text(target : @graph.TargetChoice) -> String {
  match target {
    Known => "known"
    Unknown(file~) => "unknown(\{file})"
  }
}

///|
/// The graph of the entry named `name`, as lines: each call with its
/// resolution and target, and each expanded function with its start line.
fn target_calls(result : ScanResult, name : String) -> String {
  let lines : Array[String] = []
  for entry in result.entries() {
    if entry.declaration().id().display_name() != name {
      continue
    }
    let graph = entry.graph().unwrap()
    for node in graph.nodes() {
      if node.id == graph.root().id {
        continue
      }
      match node.kind() {
        Call(callee~, resolution~, target~) => {
          let how = match resolution {
            Expanded(key) => "expanded \{key.name}"
            BackEdge(key) => "back edge \{key.name}"
            DepthLimit(key) => "depth limit \{key.name}"
            Unresolved(reason) => "unresolved \{reason.code()}"
            Local(..) => "local"
          }
          lines.push("call \{callee} \{how} \{target_choice_text(target)}")
        }
        Function(key) =>
          lines.push("fn \{key.name} \{node.span.file}:\{node.span.start_line}")
        _ => ()
      }
    }
  }
  lines.join("\n")
}

///|
/// The entry coverage records of one dimension: the entry's name, status
/// and reasons.
fn target_coverage(result : ScanResult, dimension : String) -> String {
  let names : Map[String, String] = Map([])
  for e in result.entries() {
    names[e.id().text()] = e.declaration().id().display_name()
  }
  result
  .coverage()
  .filter(r => r.dimension == dimension && names.contains(r.scope_id))
  .map(r => {
    let reasons = if r.reasons.length() == 0 {
      ""
    } else {
      " " + r.reasons.join("; ")
    }
    "\{names[r.scope_id]} \{r.status.text()}\{reasons}"
  })
  .collect()
  .join("\n")
}

///|
fn target_entries(result : ScanResult) -> String {
  result
  .entries()
  .map(e => {
    let id = e.declaration().id()
    "\{id.display_name()}@\{id.start_line()} \{e.status().text()}"
  })
  .collect()
  .join("\n")
}

///|
let mutually_exclusive_source : String =
  #|#cfg(target="native")
  #|fn choose(alpha : Bool) -> Int {
  #|  if alpha {
  #|    10
  #|  } else {
  #|    11
  #|  }
  #|}
  #|#cfg(target="js")
  #|fn choose(alpha : Bool) -> Int {
  #|  if alpha {
  #|    20
  #|  } else {
  #|    21
  #|  }
  #|}
  #|fn caller(alpha : Bool) -> Int {
  #|  choose(alpha)
  #|}

///|
test "mutually exclusive callees: only the target's definition is expanded" {
  let file = exact_file("src/p/a.mbt", mutually_exclusive_source)
  // Native: the native `choose` (line 1) is the one entry of that name, the
  // call resolves to it, and the expansion is its body.
  let native = target_scan(target_repository("native", [file]))
  inspect(
    target_entries(native),
    content=(
      #|caller@17 complete
      #|choose@1 complete
    ),
  )
  inspect(
    target_calls(native, "caller"),
    content=(
      #|call choose expanded choose known
      #|fn choose src/p/a.mbt:1
    ),
  )
  // The expanded body is the native one: its branches return 10 and 11.
  let native_graph = native.entries().collect()[0].graph().unwrap()
  let branch_lines = native_graph
    .nodes()
    .filter(n => n.kind() is If(..))
    .map(n => n.span.start_line)
    .collect()
  assert_eq(branch_lines, [3])
  // JS: the js `choose` (line 9) only.
  let js = target_scan(target_repository("js", [file]))
  inspect(
    target_entries(js),
    content=(
      #|caller@17 complete
      #|choose@9 complete
    ),
  )
  inspect(
    target_calls(js, "caller"),
    content=(
      #|call choose expanded choose known
      #|fn choose src/p/a.mbt:9
    ),
  )
  let js_graph = js.entries().collect()[0].graph().unwrap()
  let js_branches = js_graph
    .nodes()
    .filter(n => n.kind() is If(..))
    .map(n => n.span.start_line)
    .collect()
  assert_eq(js_branches, [11])
}

///|
test "an excluded-only callee is unresolved, never expanded" {
  let source =
    #|#cfg(target="js")
    #|fn js_only() -> Int {
    #|  42
    #|}
    #|fn caller() -> Int {
    #|  js_only()
    #|}
  let file = exact_file("src/p/a.mbt", source)
  let native = target_scan(target_repository("native", [file]))
  inspect(target_entries(native), content="caller@5 complete")
  inspect(
    target_calls(native, "caller"),
    content="call js_only unresolved no_definition known",
  )
  // Not even suggested as a candidate.
  let resolver = @resolve.Resolver::new(
    target_repository("native", [file]).workspace(),
  )
  let named = match resolver.function(home="m/p", name="js_only") {
    Ok(_) => "found"
    Err(reason) => reason.code()
  }
  inspect(named, content="no_definition")
  let js = target_scan(target_repository("js", [file]))
  inspect(
    target_calls(js, "caller"),
    content=(
      #|call js_only expanded js_only known
      #|fn js_only src/p/a.mbt:1
    ),
  )
}

///|
test "parser-only: an excluded inherent method does not shadow an included impl" {
  // Name lookup prefers an inherent `T::run` over a trait impl of the same
  // name. The inherent one is built only for js; for native the impl is the
  // only `T::run`, and the call resolves to it.
  let source =
    #|struct T {}
    #|trait Run {
    #|  run(Self) -> Int
    #|}
    #|#cfg(target="js")
    #|fn T::run(self : T) -> Int {
    #|  1
    #|}
    #|impl Run for T with run(self) {
    #|  2
    #|}
    #|fn caller(t : T) -> Int {
    #|  T::run(t)
    #|}
  let file = exact_file("src/p/a.mbt", source)
  let native = target_scan(target_repository("native", [file]))
  inspect(
    target_calls(native, "caller"),
    content=(
      #|call T::run expanded T::run known
      #|fn T::run src/p/a.mbt:9
    ),
  )
  let resolver = @resolve.Resolver::new(
    target_repository("native", [file]).workspace(),
  )
  inspect(
    resolver
    .methods_named(home="m/p", method_name="run")
    .map(k => k.name)
    .join(","),
    content="T::run",
  )
  // For js the inherent method shadows the impl, as name lookup always did.
  let js = target_scan(target_repository("js", [file]))
  inspect(
    target_calls(js, "caller"),
    content=(
      #|call T::run expanded T::run known
      #|fn T::run src/p/a.mbt:5
    ),
  )
}

///|
let uncertain_source : String =
  #|#cfg(platform="linux")
  #|fn uncertain(alpha : Bool) -> Int {
  #|  if alpha {
  #|    1
  #|  } else {
  #|    0
  #|  }
  #|}
  #|fn caller(alpha : Bool) -> Int {
  #|  uncertain(alpha)
  #|}

///|
test "an unknown item-level gate is kept and stays unknown" {
  let file = exact_file("src/p/a.mbt", uncertain_source)
  let result = target_scan(target_repository("native", [file]))
  // Not silently excluded: still an entry, partial.
  inspect(
    target_entries(result),
    content=(
      #|caller@9 complete
      #|uncertain@1 partial
    ),
  )
  let decl = result
    .inventory()
    .declarations()
    .filter(d => d.id().name() == "uncertain")
    .collect()[0]
  inspect(
    exact_target_text(decl.target()),
    content="unknown #cfg(platform=\"linux\")",
  )
  // The resolver keeps the definition and its unknown marker; the call to it
  // in the graph says its target is not known.
  inspect(
    target_calls(result, "caller"),
    content=(
      #|call uncertain expanded uncertain unknown(src/p/a.mbt)
      #|fn uncertain src/p/a.mbt:1
    ),
  )
  // The caller's own structure is complete; its resolution coverage is
  // partial, naming the call whose target is not known.
  inspect(
    target_coverage(result, "resolution"),
    content=(
      #|caller partial unknown target for uncertain: src/p/a.mbt
      #|uncertain complete
    ),
  )
}

///|
test "parser-only: an ambiguity with an unknown item-level gate says so" {
  let source =
    #|#cfg(platform="linux")
    #|fn k() -> Int {
    #|  1
    #|}
    #|fn k() -> Int {
    #|  2
    #|}
    #|fn caller() -> Int {
    #|  k()
    #|}
  let result = target_scan(
    target_repository("native", [exact_file("src/p/a.mbt", source)]),
  )
  inspect(
    target_calls(result, "caller"),
    content="call k unresolved ambiguous unknown(src/p/a.mbt)",
  )
}

///|
test "a known item-level gate does not cancel an unknown file-level condition" {
  let source =
    #|#cfg(target="native")
    #|fn gated() -> Int {
    #|  1
    #|}
    #|fn caller() -> Int {
    #|  gated()
    #|}
  let file = @inventory.RepositoryFile::new(
    path="src/p/a.mbt",
    text=Some(source),
    read_error=None,
    target_condition=None,
    unknown_target=true,
  )
  let result = target_scan(
    target_repository("native", [file], unknown_targets=["a.mbt"]),
  )
  inspect(
    target_calls(result, "caller"),
    content=(
      #|call gated expanded gated unknown(src/p/a.mbt)
      #|fn gated src/p/a.mbt:1
    ),
  )
  for entry in result.entries() {
    assert_eq(entry.status().text(), "partial")
    assert_true(
      entry.reasons().collect().join("; ").contains("file is not understood"),
    )
  }
  inspect(
    target_coverage(result, "resolution"),
    content=(
      #|gated complete
      #|caller partial unknown target for gated: src/p/a.mbt
    ),
  )
}

///|
/// The supported `#cfg` forms, each with the targets it holds for. Checked
/// against moonc v1.0.0-rc1: two `#cfg` attributes on one declaration draw an
/// "unused attribute" warning, yet the declaration exists exactly where both
/// hold (the last row: native only, not js and not wasm).
let gate_matrix : Array[(String, Array[String])] = [
  ("#cfg(target=\"native\")", ["native"]),
  ("#cfg(target=\"js\")", ["js"]),
  ("#cfg(target=\"wasm\")", ["wasm"]),
  ("#cfg(target=\"wasm-gc\")", ["wasm-gc"]),
  ("#cfg(any(target=\"js\", target=\"wasm\"))", ["js", "wasm"]),
  ("#cfg(all(target=\"native\"))", ["native"]),
  ("#cfg(all(target=\"native\", target=\"js\"))", []),
  ("#cfg(not(target=\"native\"))", ["js", "wasm", "wasm-gc"]),
  ("#cfg(not(any(target=\"wasm\", target=\"wasm-gc\")))", ["native", "js"]),
  (
    "#cfg(any(target=\"js\", target=\"native\"))\n#cfg(not(target=\"js\"))",
    ["native"],
  ),
]

///|
test "inventory and resolver agree on every supported gate and target" {
  for row in gate_matrix {
    let (gate, holds_for) = row
    let source = gate +
      "\nfn g() -> Int {\n  1\n}\nfn caller() -> Int {\n  g()\n}\n"
    for target in ["native", "js", "wasm", "wasm-gc"] {
      let repository = target_repository(target, [
        exact_file("src/p/a.mbt", source),
      ])
      let result = target_scan(repository)
      let decl = result
        .inventory()
        .declarations()
        .filter(d => d.id().name() == "g")
        .collect()[0]
      let included = decl.target() is Included
      assert_eq(included, holds_for.contains(target), msg="\{gate} \{target}")
      let resolver = @resolve.Resolver::new(repository.workspace())
      let indexed = resolver.function(home="m/p", name="g") is Ok(_)
      assert_eq(indexed, included, msg="\{gate} \{target}")
      let exact = resolver.exact(decl.id().exact_definition(full_package="m/p"))
      assert_eq(exact is Ok(_), included, msg="\{gate} \{target}")
      let expected = if included {
        "call g expanded g known\nfn g src/p/a.mbt:1"
      } else {
        "call g unresolved no_definition known"
      }
      assert_eq(
        target_calls(result, "caller"),
        expected,
        msg="\{gate} \{target}",
      )
    }
  }
}

///|
/// Two `#cfg` alternatives of one record, whose field has a different type
/// on each target; the native one is written first, so an index that kept
/// both would keep the js one.
let record_gate_source : String =
  #|struct NativeBox {}
  #|struct JsBox {}
  #|fn NativeBox::get(self : NativeBox) -> Int { 1 }
  #|fn JsBox::get(self : JsBox) -> Int { 2 }
  #|#cfg(target="native")
  #|struct Holder { inner : NativeBox }
  #|#cfg(target="js")
  #|struct Holder { inner : JsBox }
  #|fn caller(h : Holder) -> Int {
  #|  h.inner.get()
  #|}

///|
test "a record excluded for the target does not type its fields" {
  let file = exact_file("src/p/a.mbt", record_gate_source)
  let native = target_scan(target_repository("native", [file]))
  inspect(
    target_calls(native, "caller"),
    content=(
      #|call h.inner.get expanded NativeBox::get known
      #|fn NativeBox::get src/p/a.mbt:3
    ),
  )
  let js = target_scan(target_repository("js", [file]))
  inspect(
    target_calls(js, "caller"),
    content=(
      #|call h.inner.get expanded JsBox::get known
      #|fn JsBox::get src/p/a.mbt:4
    ),
  )
}
