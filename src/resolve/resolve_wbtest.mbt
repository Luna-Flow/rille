// Differential tests for the reverse method index: `Resolver::methods_named`
// (indexed) must agree with `Resolver::methods_named_scan` (the linear scan it
// replaces) on every name, and on the shadowing inherent-over-trait-impl rule.

///|
fn test_workspace(
  packages : Array[(String, Array[(String, String)], Array[(String, String)])],
) -> Workspace {
  let map : Map[String, PackageSource] = Map([])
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
fn names(keys : Array[@graph.FnKey]) -> Array[String] {
  let out = keys.map(k => k.name)
  out.sort()
  out
}

///|
/// The linear scan that `methods_named` replaces: the reference oracle for the
/// differential test, reimplemented here (whitebox) over the private index.
fn scan_methods_named(
  resolver : Resolver,
  home : String,
  method_name : String,
) -> Array[@graph.FnKey] {
  guard resolver.index(home) is Some(index) else { return [] }
  let suffix = "::" + method_name
  let out = []
  for key, defs in index.inherent {
    if key.has_suffix(suffix) {
      for d in defs {
        out.push(d.key)
      }
    }
  }
  for key, defs in index.impls {
    if key.has_suffix(suffix) && !index.inherent.contains(key) {
      for d in defs {
        out.push(d.key)
      }
    }
  }
  out.sort()
  out
}

///|
// oracle: A (the old linear scan is the reference for the new index)
test "methods_named agrees with the linear scan on every name" {
  let source =
    #|fn free_a() -> Unit { () }
    #|fn free_b() -> Unit { () }
    #|struct A {}
    #|struct B {}
    #|fn A::size(self : A) -> Int { 1 }
    #|fn B::size(self : B) -> Int { 2 }
    #|fn A::name(self : A) -> String { "a" }
    #|impl Show for A with output(self, logger) {
    #|  logger.write_string("a")
    #|}
    #|fn A::hidden(self : A) -> Unit { () }
    #|impl Marker for A with hidden(self) -> Int { 1 }
  let resolver = Resolver::new(test_workspace([("m", [("a.mbt", source)], [])]))
  let probes = [
    "size", "name", "output", "hidden", "free_a", "free_b", "missing", "",
  ]
  for name in probes {
    assert_eq(
      resolver.methods_named(home="m", method_name=name),
      scan_methods_named(resolver, "m", name),
    )
  }
}

///|
// oracle: A (names written by hand from the literal source)
test "methods_named returns inherent and trait-impl methods, inherent first" {
  let source =
    #|fn free_a() -> Unit { () }
    #|struct A {}
    #|struct B {}
    #|fn A::size(self : A) -> Int { 1 }
    #|fn B::size(self : B) -> Int { 2 }
    #|fn A::name(self : A) -> String { "a" }
    #|impl Show for A with output(self, logger) {
    #|  logger.write_string("a")
    #|}
    #|fn A::hidden(self : A) -> Unit { () }
    #|impl Marker for A with hidden(self) -> Int { 1 }
  let resolver = Resolver::new(test_workspace([("m", [("a.mbt", source)], [])]))
  assert_eq(names(resolver.methods_named(home="m", method_name="size")), [
    "A::size", "B::size",
  ])
  assert_eq(names(resolver.methods_named(home="m", method_name="name")), [
    "A::name",
  ])
  assert_eq(names(resolver.methods_named(home="m", method_name="output")), [
    "A::output",
  ])
  // Inherent `A::hidden` shadows the trait-impl `A::hidden`.
  assert_eq(names(resolver.methods_named(home="m", method_name="hidden")), [
    "A::hidden",
  ])
  // Free functions are not methods.
  assert_eq(resolver.methods_named(home="m", method_name="free_a"), [])
  assert_eq(resolver.methods_named(home="m", method_name="missing"), [])
}
