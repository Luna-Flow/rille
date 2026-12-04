// Walker tests on literal sources. Expected outlines are written by hand
// from the sources; the printer below uses only the graph's interface.

///|
fn workspace(
  packages : Array[(String, Array[(String, String)], Array[(String, String)])],
) -> @resolve.Workspace {
  let map : Map[String, @resolve.PackageSource] = Map([])
  for p in packages {
    let (path, files, imports) = p
    map[path] = {
      path,
      files: files.map(f => @source.SourceFile::{ path: f.0, text: f.1, }),
      imports: Map::from_array(imports),
      unknown_target_files: [],
    }
  }
  { module_name: "m", target: "native", load: path => map.get(path), }
}

///|
fn kind_text(kind : @graph.NodeKind) -> String {
  match kind {
    Function(key) => "`\{key.name}`"
    If(cond~) | Guard(cond~) | ArmGuard(cond~) | While(cond~) => "`\{cond}`"
    Match(scrutinee~) => "`\{scrutinee}`"
    Arm(pattern~) => "`\{pattern}`"
    For(cond~) =>
      match cond {
        Some(c) => "`\{c}`"
        None => ""
      }
    ForIn(binders~, iterable~) => "`\{binders} in \{iterable}`"
    Return(value~) =>
      match value {
        Some(v) => "`\{v}`"
        None => ""
      }
    Raise(value~) => "`\{value}`"
    Abort(args~) => "`\{args}`"
    Call(callee~, resolution~, target~) => {
      let r = match resolution {
        Expanded(key) => "-> \{key}"
        BackEdge(key) => "back-edge \{key}"
        DepthLimit(key) => "depth-limit \{key}"
        Local(name~) => "local \{name}"
        Unresolved(reason) => {
          let extra = match reason {
            UntypedReceiver(candidates~, ..) if candidates.length() > 0 =>
              " [\{candidates.map(c => c.to_string()).join(", ")}]"
            Ambiguous(definitions~, ..) =>
              " [\{definitions.map(d => "\{d.0} \{d.1.start_text()}").join(", ")}]"
            _ => ""
          }
          "unresolved: \{reason.message()}\{extra}"
        }
      }
      let mark = match target {
        Known => ""
        Unknown(file~) => " [target unknown: \{file}]"
      }
      "`\{callee}` \{r}\{mark}"
    }
    Closure(text~) => "`\{text}`"
    Try | Panic => ""
  }
}

///|
/// One line per node, indented by depth: edge, kind, line, text.
fn outline(graph : @graph.Graph) -> String {
  let buf = StringBuilder()
  fn visit(node : @graph.Node, edge : String, indent : Int32) -> Unit {
    buf.write_string(" ".repeat(indent * 2))
    if edge != "" {
      buf.write_string("\{edge}: ")
    }
    buf.write_string("\{node.kind().name()} @\{node.span.start_line}")
    let text = kind_text(node.kind())
    if text != "" {
      buf.write_string(" \{text}")
    }
    buf.write_string("\n")
    for child in graph.children(node) {
      visit(child.1, child.0.name(), indent + 1)
    }
  }
  visit(graph.root(), "", 0)
  buf.to_string()
}

///|
fn draw(ws : @resolve.Workspace, entry : String, depth : Int32) -> String {
  try @walk.draw(ws, package_path="m", entry~, depth~) catch {
    e => "error: \{e}"
  } noraise {
    graph => outline(graph)
  }
}

///|
fn draw_one(source : String, entry : String, depth~ : Int32 = 1) -> String {
  draw(workspace([("m", [("a.mbt", source)], [])]), entry, depth)
}

///|
// (outline written by hand from the literal source)
test "if, else if, else" {
  let source =
    #|fn f(x : Int) -> Int {
    #|  if x > 0 {
    #|    1
    #|  } else if x < 0 {
    #|    return -1
    #|  } else {
    #|    0
    #|  }
    #|}
  inspect(
    draw_one(source, "f"),
    content=(
      #|fn @1 `f`
      #|  body: if @2 `x > 0`
      #|    else: if @4 `x < 0`
      #|      then: return @5 `-1`
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "guard, match arms with guards, early exits" {
  let source =
    #|fn f(x : Int?, y : Int) -> Int raise {
    #|  guard y != 0 else { abort("zero") }
    #|  match x {
    #|    Some(v) if v > y => return v
    #|    Some(_) => raise Failure("small")
    #|    None => {
    #|      if y < 0 { panic() }
    #|      fail("none")
    #|    }
    #|  }
    #|}
  inspect(
    draw_one(source, "f"),
    content=(
      #|fn @1 `f`
      #|  body: guard @2 `y != 0`
      #|    else: abort @2 `"zero"`
      #|  body: match @3 `x`
      #|    arm: arm @4 `Some(v)`
      #|      guard: arm_guard @4 `v > y`
      #|      body: return @4 `v`
      #|    arm: arm @5 `Some(_)`
      #|      body: raise @5 `Failure("small")`
      #|    arm: arm @6 `None`
      #|      body: if @7 `y < 0`
      #|        then: panic @7
      #|      body: raise @8 `"none"`
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source; the shape of
// the zero arms of floating's `Binary::div_ctx`)
test "arm guards are tests, with the steps of their condition under them" {
  let source =
    #|fn zero(x : Int) -> Bool { x == 0 }
    #|fn f(a : Int, b : Int) -> Int raise {
    #|  match (a, b) {
    #|    (0, _) if zero(a) && zero(b) => 0
    #|    (0, _) => 1
    #|    (_, 0) if a > 0 => 2
    #|    _ => 3
    #|  }
    #|  try g() catch {
    #|    Failure(m) if m == "" => 4
    #|    _ => 5
    #|  }
    #|}
    #|fn g() -> Int raise { 1 }
  inspect(
    draw_one(source, "f", depth=0),
    content=(
      #|fn @2 `f`
      #|  body: match @3 `(a, b)`
      #|    arm: arm @4 `(0, _)`
      #|      guard: arm_guard @4 `zero(a) && zero(b)`
      #|        cond: call @4 `zero` depth-limit m::zero
      #|        cond: call @4 `zero` depth-limit m::zero
      #|    arm: arm @5 `(0, _)`
      #|    arm: arm @6 `(_, 0)`
      #|      guard: arm_guard @6 `a > 0`
      #|    arm: arm @7 `_`
      #|  body: try @9
      #|    body: call @9 `g` depth-limit m::g
      #|    arm: arm @10 `Failure(m)`
      #|      guard: arm_guard @10 `m == ""`
      #|    arm: arm @11 `_`
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "loops and try" {
  let source =
    #|fn f(xs : Array[Int]) -> Int {
    #|  let mut i = 0
    #|  while i < 10 { i = i + 1 }
    #|  for j = 0; j < 3; j = j + 1 { g(j) }
    #|  for x in xs { if x > 0 { break } }
    #|  try h() catch { _ => 0 }
    #|}
    #|fn g(x : Int) -> Unit { ignore(x) }
    #|fn h() -> Int raise { 1 }
  inspect(
    draw_one(source, "f", depth=0),
    content=(
      #|fn @1 `f`
      #|  body: while @3 `i < 10`
      #|  body: for @4 `j < 3`
      #|    body: call @4 `g` depth-limit m::g
      #|  body: for_in @5 `x in xs`
      #|    body: if @5 `x > 0`
      #|  body: try @6
      #|    body: call @6 `h` depth-limit m::h
      #|    arm: arm @6 `_`
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "calls: order of arguments, closures, local functions" {
  let source =
    #|fn f(x : Int) -> Int {
    #|  let k = y => y + 1
    #|  fn local(y : Int) -> Int { y }
    #|  g(h(x), local(x)) + k(x)
    #|}
    #|fn g(a : Int, b : Int) -> Int { a + b }
    #|fn h(a : Int) -> Int { a }
  inspect(
    draw_one(source, "f", depth=0),
    content=(
      #|fn @1 `f`
      #|  body: closure @2 `y => y + 1`
      #|  body: closure @3 `local`
      #|  body: call @4 `h` depth-limit m::h
      #|  body: call @4 `local` local local
      #|  body: call @4 `g` depth-limit m::g
      #|  body: call @4 `k` local k
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "unresolved calls stay in the graph with their reason" {
  let source =
    #|fn f(x : Int, t : T) -> Unit {
    #|  let y = x
    #|  y.foo()
    #|  x.foo()
    #|  t.missing()
    #|  nowhere(1)
    #|  @other.thing()
    #|  dup()
    #|  (fn() { () })()
    #|}
    #|struct T {}
    #|fn T::foo(self : T) -> Unit { () }
    #|fn U::foo(self : U) -> Unit { () }
  let ws = workspace([
    (
      "m",
      [
        ("a.mbt", source),
        ("b.mbt", "fn dup() -> Unit { () }\n"),
        ("c.mbt", "fn dup() -> Unit { () }\n"),
      ],
      [],
    ),
  ])
  inspect(
    draw(ws, "f", 1),
    content=(
      #|fn @1 `f`
      #|  body: call @3 `y.foo` unresolved: method `foo` on a value whose type is not written [m::T::foo, m::U::foo]
      #|  body: call @4 `x.foo` unresolved: no method `Int::foo` in m (a trait method or a type outside the module)
      #|  body: call @5 `t.missing` unresolved: no method `T::missing` in m (a trait method or a type outside the module)
      #|  body: call @6 `nowhere` unresolved: no definition of `nowhere` in m
      #|  body: call @7 `@other.thing` unresolved: package alias @other is not imported by m
      #|  body: call @8 `dup` unresolved: 2 definitions of `dup` [m::dup b.mbt:1:1, m::dup c.mbt:1:1]
      #|  body: closure @9 `fn() { () }`
      #|  body: call @9 `(fn() { () })` unresolved: the callee is an expression
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "back edges: a function on the path is not expanded again" {
  let source =
    #|fn even(n : Int) -> Bool {
    #|  if n == 0 { true } else { odd(n - 1) }
    #|}
    #|fn odd(n : Int) -> Bool {
    #|  if n == 0 { false } else { even(n - 1) }
    #|}
  inspect(
    draw_one(source, "even", depth=5),
    content=(
      #|fn @1 `even`
      #|  body: if @2 `n == 0`
      #|    else: call @2 `odd` -> m::odd
      #|      call: fn @4 `odd`
      #|        body: if @5 `n == 0`
      #|          else: call @5 `even` back-edge m::even
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "depth limit" {
  let source =
    #|fn a() -> Unit { b() }
    #|fn b() -> Unit { c() }
    #|fn c() -> Unit { if true { () } }
  inspect(
    draw_one(source, "a", depth=0),
    content=(
      #|fn @1 `a`
      #|  body: call @1 `b` depth-limit m::b
      #|
    ),
  )
  inspect(
    draw_one(source, "a", depth=1),
    content=(
      #|fn @1 `a`
      #|  body: call @1 `b` -> m::b
      #|    call: fn @2 `b`
      #|      body: call @2 `c` depth-limit m::c
      #|
    ),
  )
  inspect(
    draw_one(source, "a", depth=2),
    content=(
      #|fn @1 `a`
      #|  body: call @1 `b` -> m::b
      #|    call: fn @2 `b`
      #|      body: call @2 `c` -> m::c
      #|        call: fn @3 `c`
      #|          body: if @3 `true`
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "packages, methods, written types and using" {
  let main =
    #|using @num { type Num, half }
    #|struct Box { v : @num.Num }
    #|fn Box::get(self : Box) -> @num.Num { self.v }
    #|fn f(b : Box, n : Num) -> Unit {
    #|  b.v.twice()
    #|  n.twice()
    #|  b.get()
    #|  half(n)
    #|  @num.Num::make()
    #|  Box::get(b)
    #|  b |> Box::get
    #|}
  let num =
    #|pub struct Num {}
    #|pub fn Num::twice(self : Num) -> Num { self }
    #|pub fn Num::make() -> Num { {} }
    #|pub fn half(n : Num) -> Num { n }
  let ws = workspace([
    ("m", [("a.mbt", main)], [("num", "m/num")]),
    ("m/num", [("num.mbt", num)], []),
  ])
  inspect(
    draw(ws, "f", 0),
    content=(
      #|fn @4 `f`
      #|  body: call @5 `b.v.twice` depth-limit m/num::Num::twice
      #|  body: call @6 `n.twice` depth-limit m/num::Num::twice
      #|  body: call @7 `b.get` depth-limit m::Box::get
      #|  body: call @8 `half` depth-limit m/num::half
      #|  body: call @9 `@num.Num::make` depth-limit m/num::Num::make
      #|  body: call @10 `Box::get` depth-limit m::Box::get
      #|  body: call @11 `Box::get` depth-limit m::Box::get
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "trait impl methods and self without a written type" {
  let source =
    #|struct P {}
    #|impl Show for P with output(self, logger) {
    #|  self.helper()
    #|  logger.write_string("p")
    #|}
    #|fn P::helper(self : P) -> Unit { () }
  let ws = workspace([("m", [("a.mbt", source)], [])])
  inspect(
    draw(ws, "P::output", 0),
    content=(
      #|fn @2 `P::output`
      #|  body: call @3 `self.helper` depth-limit m::P::helper
      #|  body: call @4 `logger.write_string` unresolved: method `write_string` on a value whose type is not written
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "entry errors" {
  let ws = workspace([
    (
      "m",
      [
        (
          "a.mbt", "fn f() -> Unit { () }\nfn f() -> Unit { () }\nextern \"c\" fn e() -> Unit = \"e\"\n",
        ),
      ],
      [],
    ),
  ])
  inspect(draw(ws, "g", 1), content="error: no definition of `g` in m")
  inspect(draw(ws, "f", 1), content="error: 2 definitions of `f`")
  inspect(draw(ws, "e", 1), content="error: m::e is an extern stub")
  inspect(
    try @walk.draw(ws, package_path="x", entry="f", depth=1) catch {
      e => "error: \{e}"
    } noraise {
      _ => "drawn"
    },
    content="error: package x is outside the module or cannot be read",
  )
}

///|
// (candidates written by hand from the literal source)
test "an unqualified entry that only methods have suggests them" {
  let source =
    #|struct A { x : Int }
    #|struct B { x : Int }
    #|fn A::add(self : A) -> Int { self.x }
    #|fn B::add(self : B) -> Int { self.x }
    #|fn A::div(self : A) -> Int { self.x }
    #|fn plain() -> Unit { () }
  let ws = workspace([("m", [("a.mbt", source)], [])])
  inspect(
    draw(ws, "div", 0),
    content="error: no definition of `div` in m; did you mean `A::div`?",
  )
  inspect(
    draw(ws, "add", 0),
    content="error: no definition of `add` in m; did you mean one of `A::add`, `B::add`?",
  )
  // a qualified name and a name no method has get no suggestion
  inspect(
    draw(ws, "B::div", 0),
    content="error: no definition of `B::div` in m",
  )
  inspect(draw(ws, "mul", 0), content="error: no definition of `mul` in m")
}

///|
// (outline written by hand from the literal source)
test "ids: same source, same ids; an edit above a function keeps its ids" {
  let body =
    #|fn f(x : Int) -> Int {
    #|  if x > 0 { g(x) } else { 0 }
    #|}
    #|fn g(x : Int) -> Int {
    #|  match x { 1 => 1; _ => 2 }
    #|}
  let before = "fn other() -> Unit { () }\n" + body
  let after = "fn other() -> Unit {\n  let _ = 1\n  ()\n}\n// moved\n" + body
  let ws1 = workspace([("m", [("a.mbt", before)], [])])
  let ws2 = workspace([("m", [("a.mbt", after)], [])])
  let g1 = @walk.draw(ws1, package_path="m", entry="f", depth=1)
  let g1_again = @walk.draw(ws1, package_path="m", entry="f", depth=1)
  let g2 = @walk.draw(ws2, package_path="m", entry="f", depth=1)
  // (the same input twice gives the same bytes)
  assert_eq(g1.to_json().stringify(), g1_again.to_json().stringify())
  let ids1 = g1.nodes().map(n => (n.id, n.site)).collect()
  let ids2 = g2.nodes().map(n => (n.id, n.site)).collect()
  assert_eq(ids1, ids2)
  // The lines moved by four.
  assert_eq(g2.root().span.start_line - g1.root().span.start_line, 4)
  inspect(
    g1.nodes().map(n => "\{n.id} | \{n.site}").join("\n"),
    content=(
      #|m::f | m::f
      #|m::f/body0 | m::f#body0
      #|m::f/body0/then0 | m::f#body0/then0
      #|m::f/body0/then0/call0 | m::g
      #|m::f/body0/then0/call0/body0 | m::g#body0
      #|m::f/body0/then0/call0/body0/arm0 | m::g#body0/arm0
      #|m::f/body0/then0/call0/body0/arm1 | m::g#body0/arm1
    ),
  )
}

///|
// (outline written by hand; b.mbt and d.mbt are marked by hand as
// files of unknown target condition)
test "calls into files of unknown target condition are marked" {
  let source =
    #|fn f() -> Unit {
    #|  g()
    #|  h()
    #|  k()
    #|}
  let map : Map[String, @resolve.PackageSource] = {
    "m": {
      path: "m",
      files: [
        { path: "a.mbt", text: source, },
        { path: "b.mbt", text: "fn g() -> Unit { () }\n", },
        {
          path: "c.mbt",
          text: "fn h() -> Unit { () }\nfn k() -> Unit { () }\n",
        },
        { path: "d.mbt", text: "fn h() -> Unit { () }\n", },
      ],
      imports: Map([]),
      unknown_target_files: ["b.mbt", "d.mbt"],
    },
  }
  inspect(
    draw(
      { module_name: "m", target: "native", load: path => map.get(path), },
      "f",
      0,
    ),
    content=(
      #|fn @1 `f`
      #|  body: call @2 `g` depth-limit m::g [target unknown: b.mbt]
      #|  body: call @3 `h` unresolved: 2 definitions of `h` [m::h c.mbt:1:1, m::h d.mbt:1:1] [target unknown: d.mbt]
      #|  body: call @4 `k` depth-limit m::k
      #|
    ),
  )
}

///|
// (outline written by hand: the package's own `fail` is a call,
// `abort` of core is an exit)
test "a package's own fail is a call, not an exit" {
  let source =
    #|fn f() -> Unit {
    #|  fail("x")
    #|  abort("y")
    #|}
    #|fn fail(message : String) -> Unit { ignore(message) }
  inspect(
    draw_one(source, "f", depth=0),
    content=(
      #|fn @1 `f`
      #|  body: call @2 `fail` depth-limit m::fail
      #|  body: abort @3 `"y"`
      #|
    ),
  )
}

///|
// (counting loader: each package is read once per resolver; draw
// delegates to draw_with and gives the same bytes)
test "draw_with reuses the resolver cache; draw delegates" {
  let loads : Ref[Int32] = { val: 0, }
  let ws : @resolve.Workspace = {
    module_name: "m",
    target: "native",
    load: (path : String) => {
      loads.val += 1
      Some({
        path,
        files: [
          {
            path: "a.mbt",
            text: "fn f() -> Int { g() }\nfn g() -> Int { if true { 1 } else { 2 } }\n",
          },
        ],
        imports: Map([]),
        unknown_target_files: [],
      })
    },
  }
  let resolver = @resolve.Resolver::new(ws)
  let g1 = @walk.draw_with(resolver, package_path="m", entry="f", depth=1)
  let g2 = @walk.draw_with(resolver, package_path="m", entry="g", depth=0)
  // Both entries needed the one package; the cache read it once.
  assert_eq(loads.val, 1)
  assert_eq(g1.entry, "f")
  assert_eq(g2.entry, "g")
  // draw (a fresh resolver) gives the same graph, byte for byte.
  let via_draw = @walk.draw(ws, package_path="m", entry="f", depth=1)
  assert_eq(g1.to_json().stringify(), via_draw.to_json().stringify())
  // The fresh resolver loaded the package once more.
  assert_eq(loads.val, 2)
}

///|
// (the resolver reports the target of its workspace)
test "Resolver::target is the workspace target" {
  let ws : @resolve.Workspace = {
    module_name: "m",
    target: "js",
    load: _ => None,
  }
  assert_eq(@resolve.Resolver::new(ws).target(), "js")
}

///|
/// A trait impl and an inherent method that print the same key `m::T::run`.
/// The impl calls `T::run`, which name lookup resolves to the inherent
/// method (inherent first); the inherent method calls itself.
let same_key_source : String =
  #|struct T {}
  #|trait Run {
  #|  run(Self, Int) -> Int
  #|}
  #|impl Run for T with run(self, n) {
  #|  T::run(self, n)
  #|}
  #|fn T::run(self : T, n : Int) -> Int {
  #|  if n == 0 { 0 } else { T::run(self, n - 1) }
  #|}

///|
fn draw_impl_run(depth : Int32) -> String {
  let resolver = @resolve.Resolver::new(
    workspace([("m", [("a.mbt", same_key_source)], [])]),
  )
  let key : @resolve.ExactDefinitionKey = {
    package_path: "m",
    file: "a.mbt",
    kind: TraitImpl,
    owner: "T",
    name: "run",
    start_line: 5,
    start_col: 1,
  }
  try @walk.draw_exact(resolver, key, depth~) catch {
    e => "error: \{e}"
  } noraise {
    graph => outline(graph)
  }
}

///|
// (outline written by hand from the literal source)
test "same display key, different declarations: not a back edge" {
  // The impl (line 5) calls the inherent method (line 8): a different
  // function that prints the same key. It is expanded, not mistaken for a
  // recursive call; the inherent method's call to itself is the back edge.
  inspect(
    draw_impl_run(3),
    content=(
      #|fn @5 `T::run`
      #|  body: call @6 `T::run` -> m::T::run
      #|    call: fn @8 `T::run`
      #|      body: if @9 `n == 0`
      #|        else: call @9 `T::run` back-edge m::T::run
      #|
    ),
  )
  // Depth still limits the nonrecursive call.
  inspect(
    draw_impl_run(0),
    content=(
      #|fn @5 `T::run`
      #|  body: call @6 `T::run` depth-limit m::T::run
      #|
    ),
  )
}

///|
// (outline written by hand from the literal source)
test "direct recursion is a back edge at any depth" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  if n == 0 { 0 } else { f(n - 1) }
    #|}
  for depth in [0, 1, 5] {
    inspect(
      draw_one(source, "f", depth~),
      content=(
        #|fn @1 `f`
        #|  body: if @2 `n == 0`
        #|    else: call @2 `f` back-edge m::f
        #|
      ),
    )
  }
}
