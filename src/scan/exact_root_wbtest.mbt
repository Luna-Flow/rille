// Exact root identity: every selected declaration is drawn from its own
// declaration identity, never by looking its display name up again. Each
// fixture below is source the MoonBit parser accepts; the ones the compiler
// would reject (two definitions of one name for one target) are marked
// "parser-only" in their test names. Every expected value is written by hand
// from the fixture text.

///|
fn exact_file(path : String, text : String) -> @inventory.RepositoryFile {
  @inventory.RepositoryFile::new(
    path~,
    text=Some(text),
    read_error=None,
    target_condition=None,
    unknown_target=false,
  )
}

///|
fn exact_repository(
  files : Array[@inventory.RepositoryFile],
) -> @inventory.Repository {
  @inventory.Repository::new(
    module_name="m",
    source_dir="src",
    target="native",
    packages=[
      @inventory.RepositoryPackage::new(
        path="p",
        imports=Map([]),
        config_error=None,
        files~,
        unknown_targets=[],
      ),
    ],
  )
}

///|
fn exact_scan(
  repository : @inventory.Repository,
  selection~ : @inventory.Selection = @inventory.Selection::none(),
) -> ScanResult raise {
  scan(
    repository,
    selection,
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
/// One line per entry: its declaration, its status, and the root of its graph
/// (kind, owner and start line of the function the root names), so a graph
/// drawn for another declaration shows up as a mismatch.
fn exact_outline(result : ScanResult) -> String {
  let lines : Array[String] = []
  for entry in result.entries() {
    let id = entry.declaration().id()
    let declared = "\{id.kind().name()} \{id.display_name()} \{id.file()}:\{id.start_line()}"
    let root = match entry.graph() {
      Some(graph) => {
        let node = graph.root()
        let same = node.span == entry.declaration().span()
        "root \{node.span.start_line}" + (if same { " same-span" } else { "" })
      }
      None => "no graph: " + entry.reasons().collect().join("; ")
    }
    lines.push("\{declared} \{entry.status().text()} \{root}")
  }
  lines.join("\n")
}

///|
fn exact_target_text(target : @inventory.DeclarationTarget) -> String {
  match target {
    Included => "included"
    Excluded(raw) => "excluded " + raw
    Unknown(raw) => "unknown " + raw
  }
}

///|
/// Each drawn entry's root has the span of its own declaration.
fn assert_roots_match(result : ScanResult) -> Unit raise {
  for entry in result.entries() {
    match entry.graph() {
      Some(graph) => assert_eq(graph.root().span, entry.declaration().span())
      None => ()
    }
  }
}

///|
test "same display name in different files: one graph each" {
  let result = exact_scan(
    exact_repository([
      exact_file(
        "src/p/a.mbt", "fn f(x : Bool) -> Int {\n  if x { 1 } else { 0 }\n}\n",
      ),
      exact_file(
        "src/p/b.mbt", "\n\nfn f(y : Bool) -> Int {\n  if y { 2 } else { 3 }\n}\n",
      ),
    ]),
  )
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content=(
      #|fn f src/p/a.mbt:1 complete root 1 same-span
      #|fn f src/p/b.mbt:3 complete root 3 same-span
    ),
  )
}

///|
test "parser-only: two declarations with one name in one file" {
  // The compiler rejects this module; the parser accepts it, and the
  // inventory lists both. Each is drawn from its own identity.
  let result = exact_scan(
    exact_repository([
      exact_file(
        "src/p/a.mbt", "fn f(x : Bool) -> Int {\n  if x { 1 } else { 0 }\n}\nfn f(y : Bool) -> Int {\n  if y { 2 } else { 3 }\n}\n",
      ),
    ]),
  )
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content=(
      #|fn f src/p/a.mbt:1 complete root 1 same-span
      #|fn f src/p/a.mbt:4 complete root 4 same-span
    ),
  )
}

///|
test "an inherent method does not replace a trait impl of the same name" {
  // `T::render` is both an inherent method and the impl of `Render`. Name
  // resolution prefers the inherent method; the impl's entry must still get
  // the impl's own body.
  let source =
    #|struct T {}
    #|trait Render {
    #|  render(Self) -> Int
    #|}
    #|fn T::render(self : T) -> Int {
    #|  if self == self { 1 } else { 0 }
    #|}
    #|impl Render for T with render(self) {
    #|  guard self == self else { return 2 }
    #|  3
    #|}
  let result = exact_scan(exact_repository([exact_file("src/p/a.mbt", source)]))
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content=(
      #|method T::render src/p/a.mbt:5 complete root 5 same-span
      #|impl T::render src/p/a.mbt:8 complete root 8 same-span
    ),
  )
  // The impl's graph is the impl's body (a `guard`), the method's an `if`.
  let kinds : Array[String] = []
  for entry in result.entries() {
    let graph = entry.graph().unwrap()
    let first = graph.children(graph.root()).collect()
    kinds.push(
      "\{entry.declaration().id().kind().name()}: \{first.map(c => c.1.kind_name()).join(" ")}",
    )
  }
  inspect(kinds.join("\n"), content="method: if\nimpl: guard")
}

///|
test "an extern stub does not replace a body of the same name" {
  // `g` is an extern stub in one file and a body in another. The stub is not
  // an entry; the body is drawn from its own identity, never reported as the
  // stub.
  let result = exact_scan(
    exact_repository([
      exact_file("src/p/a.mbt", "extern \"c\" fn g(x : Int) -> Int = \"g\"\n"),
      exact_file(
        "src/p/b.mbt", "fn g(x : Int) -> Int {\n  if x > 0 { 1 } else { 0 }\n}\n",
      ),
    ]),
  )
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content="fn g src/p/b.mbt:1 complete root 1 same-span",
  )
  // Drawing the stub itself by its exact identity is an error, not the body.
  let repository = exact_repository([
    exact_file("src/p/a.mbt", "extern \"c\" fn g(x : Int) -> Int = \"g\"\n"),
    exact_file(
      "src/p/b.mbt", "fn g(x : Int) -> Int {\n  if x > 0 { 1 } else { 0 }\n}\n",
    ),
  ])
  let resolver = @resolve.Resolver::new(repository.workspace())
  let stub = @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="g",
    start_line=1,
    start_col=1,
  )
  let drawn = try
    @walk.draw_exact(
      resolver,
      stub.exact_definition(full_package="m/p"),
      depth=0,
    )
  catch {
    e => "error: \{e}"
  } noraise {
    graph => "drawn at line \{graph.root().span.start_line}"
  }
  inspect(drawn, content="error: m/p::g is an extern stub")
}

///|
test "target-specific declarations: only the one built for the target" {
  // Three `h` in one file, gated to different targets by item-level `#cfg`.
  // For native only the second is built; the others are not entries, and the
  // native one is drawn from its own identity. A declaration's span starts at
  // its first attribute.
  let source =
    #|#cfg(any(target="js", target="wasm-gc"))
    #|fn h(x : Bool) -> Int {
    #|  if x { 1 } else { 0 }
    #|}
    #|#cfg(target="native")
    #|fn h(x : Bool) -> Int {
    #|  guard x else { return 2 }
    #|  3
    #|}
    #|#cfg(target="wasm")
    #|fn h(x : Bool) -> Int {
    #|  while x { break }
    #|  4
    #|}
  let repository = exact_repository([exact_file("src/p/a.mbt", source)])
  let result = exact_scan(repository)
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content="fn h src/p/a.mbt:5 complete root 5 same-span",
  )
  // The excluded declarations stay in the inventory, marked as such.
  let targets = result
    .inventory()
    .declarations()
    .map(d => "\{d.id().start_line()} \{exact_target_text(d.target())}")
    .collect()
  inspect(
    targets.join("\n"),
    content=(
      #|1 excluded #cfg(any(target="js", target="wasm-gc"))
      #|5 included
      #|10 excluded #cfg(target="wasm")
    ),
  )
  // Each excluded declaration is recorded as a diagnostic, so the entries
  // left out stay counted.
  let excluded_lines = result
    .inventory()
    .diagnostics()
    .filter(d => d.kind is TargetExcludedDeclaration)
    .map(d => d.message)
    .collect()
  inspect(
    excluded_lines.join("\n"),
    content=(
      #|declaration p:src/p/a.mbt:1:1 h is not built for target native: its #cfg(any(target="js", target="wasm-gc")) does not hold
      #|declaration p:src/p/a.mbt:10:1 h is not built for target native: its #cfg(target="wasm") does not hold
    ),
  )
  // Selecting an excluded declaration exactly is refused, not redirected.
  let excluded = @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="h",
    start_line=1,
    start_col=1,
  )
  let refused = try
    exact_scan(
      repository,
      selection=@inventory.Selection::new(packages=[], files=[], entries=[], declarations=[
        excluded,
      ]),
    )
  catch {
    e => "error: \{e}"
  } noraise {
    _ => "scanned"
  }
  assert_true(refused.contains("does not hold for this target"))
}

///|
test "an unreadable #cfg gate makes the entry partial" {
  let source =
    #|#cfg(platform="linux")
    #|fn u(x : Bool) -> Int {
    #|  if x { 1 } else { 0 }
    #|}
  let result = exact_scan(exact_repository([exact_file("src/p/a.mbt", source)]))
  assert_roots_match(result)
  let entries = result.entries().collect()
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].status().text(), "partial")
  assert_true(
    entries[0].reasons().collect().join(" ").contains("is not understood"),
  )
}

///|
test "ambiguous callees stay unresolved and explicit name lookup stays an error" {
  // `k` has two definitions for the target. Exact roots change nothing about
  // call resolution: the call in `caller` is unresolved as ambiguous, not
  // resolved to the first `k`.
  let files = [
    exact_file("src/p/a.mbt", "fn k() -> Int {\n  1\n}\n"),
    exact_file("src/p/b.mbt", "fn k() -> Int {\n  2\n}\n"),
    exact_file("src/p/c.mbt", "fn caller() -> Int {\n  k()\n}\n"),
  ]
  let repository = exact_repository(files)
  let result = exact_scan(repository)
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content=(
      #|fn k src/p/a.mbt:1 complete root 1 same-span
      #|fn k src/p/b.mbt:1 complete root 1 same-span
      #|fn caller src/p/c.mbt:1 complete root 1 same-span
    ),
  )
  let calls : Array[String] = []
  for entry in result.entries() {
    let graph = entry.graph().unwrap()
    for node in graph.nodes() {
      match node.kind() {
        Call(callee~, resolution~, ..) =>
          calls.push(
            match resolution {
              Unresolved(reason) => "\{callee} unresolved \{reason.code()}"
              _ => "\{callee} resolved"
            },
          )
        _ => ()
      }
    }
  }
  inspect(calls.join("\n"), content="k unresolved ambiguous")
  // Looking `k` up by name is still an ambiguity error, with no first match.
  let named = try
    @walk.draw(repository.workspace(), package_path="m/p", entry="k", depth=0)
  catch {
    e => "error: \{e}"
  } noraise {
    _ => "drawn"
  }
  inspect(named, content="error: 2 definitions of `k`")
}

///|
test "exact lookup has no fallback" {
  let repository = exact_repository([
    exact_file("src/p/a.mbt", "fn f() -> Int {\n  1\n}\n"),
    exact_file("src/p/b.mbt", "fn f() -> Int {\n  2\n}\n"),
  ])
  let resolver = @resolve.Resolver::new(repository.workspace())
  let key = (line : Int32, col : Int32) => {
    @inventory.DeclarationId::new(
      package_path="p",
      file="src/p/a.mbt",
      kind=@inventory.DeclarationKind::Free,
      owner="",
      name="f",
      start_line=line,
      start_col=col,
    ).exact_definition(full_package="m/p")
  }
  let draw_at = (line : Int32, col : Int32) => {
    try @walk.draw_exact(resolver, key(line, col), depth=0) catch {
      e => "error: \{e}"
    } noraise {
      graph => "drawn \{graph.root().span.start_line}"
    }
  }
  // The exact position draws that declaration.
  inspect(draw_at(1, 1), content="drawn 1")
  // A position where no declaration starts is an error: no nearest
  // declaration, no same-named declaration of another file, no suggestion.
  inspect(draw_at(2, 1), content="error: no definition of `f` in m/p")
  // The same name in another kind is another identity.
  let as_method = {
    ..key(1, 1),
    kind: @resolve.DefinitionKind::Inherent,
    owner: "T",
  }
  let drawn = try @walk.draw_exact(resolver, as_method, depth=0) catch {
    e => "error: \{e}"
  } noraise {
    _ => "drawn"
  }
  inspect(drawn, content="error: no definition of `T::f` in m/p")
}

///|
test "one exact identity listed twice is ambiguous, never the first" {
  // The same file listed twice gives two definitions with one exact
  // identity; the resolver refuses to choose.
  let repository = exact_repository([
    exact_file("src/p/a.mbt", "fn f() -> Int {\n  1\n}\n"),
    exact_file("src/p/a.mbt", "fn f() -> Int {\n  1\n}\n"),
  ])
  let resolver = @resolve.Resolver::new(repository.workspace())
  let key = @inventory.DeclarationId::new(
    package_path="p",
    file="src/p/a.mbt",
    kind=@inventory.DeclarationKind::Free,
    owner="",
    name="f",
    start_line=1,
    start_col=1,
  ).exact_definition(full_package="m/p")
  let drawn = try @walk.draw_exact(resolver, key, depth=0) catch {
    e => "error: \{e}"
  } noraise {
    _ => "drawn"
  }
  inspect(drawn, content="error: 2 definitions of `f`")
}

///|
test "an impl is not refused because an inherent stub shares its name" {
  // The shape of `Error::to_string` in moonbitlang/core `builtin/error.mbt`:
  // an inherent intrinsic stub and a `Show`-style impl that calls it. The
  // impl is drawn from its own body; its call to the stub stays unresolved
  // as an extern stub.
  let source =
    #|struct E {}
    #|trait Text {
    #|  text(Self) -> String
    #|}
    #|pub fn E::text(self : E) -> String = "%e.text"
    #|pub impl Text for E with text(self) {
    #|  E::text(self)
    #|}
  let result = exact_scan(exact_repository([exact_file("src/p/a.mbt", source)]))
  assert_roots_match(result)
  inspect(
    exact_outline(result),
    content="impl E::text src/p/a.mbt:6 complete root 6 same-span",
  )
  let calls : Array[String] = []
  for entry in result.entries() {
    for node in entry.graph().unwrap().nodes() {
      match node.kind() {
        Call(callee~, resolution=Unresolved(reason), ..) =>
          calls.push("\{callee} unresolved \{reason.code()}")
        Call(callee~, ..) => calls.push("\{callee} resolved")
        _ => ()
      }
    }
  }
  inspect(calls.join("\n"), content="E::text unresolved extern_stub")
}
