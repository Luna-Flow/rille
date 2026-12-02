// Differential tests and the benchmark for the reverse method index:
// `Resolver::methods_named` (indexed) must agree with `scan_methods_named`
// (the linear scan it replaces, reimplemented here) on every name, and on the
// shadowing inherent-over-trait-impl rule.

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
/// The linear suffix scan `methods_named` replaces, reimplemented here over the
/// private index as the differential oracle and benchmark baseline.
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

///|
/// A source with `types` types, each with `methods` methods `m0..m<methods-1>`.
fn generated_source(types : Int32, methods : Int32) -> String {
  let buf = StringBuilder()
  for t in 0..<types {
    buf.write_string("struct T\{t} {}\n")
    for m in 0..<methods {
      buf.write_string("fn T\{t}::m\{m}(self : T\{t}) -> Int { \{m} }\n")
    }
  }
  buf.to_string()
}

///|
// oracle: A (the old linear scan is the reference for the new index)
test "methods_named agrees with the linear scan on generated fixtures" {
  let resolver = Resolver::new(
    test_workspace([("m", [("a.mbt", generated_source(20, 5))], [])]),
  )
  let probes = []
  for m in 0..<5 {
    probes.push("m\{m}")
  }
  for m in 0..<5 {
    probes.push("missing\{m}")
  }
  probes.push("")
  for name in probes {
    assert_eq(
      resolver.methods_named(home="m", method_name=name),
      scan_methods_named(resolver, "m", name),
    )
  }
}

///|
// oracle: A (a mutation of one result never changes the stored index)
test "methods_named returns a defensive copy" {
  let source =
    #|struct A {}
    #|fn A::size(self : A) -> Int { 1 }
    #|fn A::name(self : A) -> String { "a" }
  let resolver = Resolver::new(test_workspace([("m", [("a.mbt", source)], [])]))
  let first = resolver.methods_named(home="m", method_name="size")
  assert_eq(first.length(), 1)
  ignore(first.pop())
  // The index still holds the key; the next query returns a fresh copy.
  let second = resolver.methods_named(home="m", method_name="size")
  assert_eq(second.length(), 1)
  assert_eq(names(second), ["A::size"])
}

///|
/// A source with `types` types, each with methods `m0..m<methods-1>`, plus a
/// single `sparse` method on `T0` only.
fn bench_source(types : Int32, methods : Int32) -> String {
  let buf = StringBuilder()
  for i in 0..<types {
    buf.write_string("struct T\{i} {}\n")
    for m in 0..<methods {
      buf.write_string("fn T\{i}::m\{m}(self : T\{i}) -> Int { \{m} }\n")
    }
  }
  buf.write_string("fn T0::sparse(self : T0) -> Int { 0 }\n")
  buf.to_string()
}

///|
fn warm_ms(
  lookup : (String) -> Array[@graph.FnKey],
  name : String,
  iters : Int32,
) -> Int64 {
  let t0 = @async.now()
  for _ in 0..<iters {
    ignore(lookup(name))
  }
  @async.now() - t0
}

///|
fn ms_list(arr : Array[Int64]) -> String {
  arr.map(x => x.to_string()).join(",")
}

///|
#skip("micro-benchmark: run with --include-skipped")
test "reverse-index vs linear-scan benchmark" {
  let scan_iters = 20000
  let index_iters = 200000
  for types in [50, 200, 800] {
    let resolver = Resolver::new(
      test_workspace([("m", [("a.mbt", bench_source(types, 2))], [])]),
    )
    let t0 = @async.now()
    ignore(resolver.methods_named(home="m", method_name="m0"))
    let cold_ms = @async.now() - t0

    guard resolver.index("m") is Some(index) else { fail("no index") }
    // Incremental reverse-index construction: `inc_rounds` builds over the
    // already-parsed maps, so a sub-millisecond single build is measurable.
    let inc_rounds = 100
    let incremental : Array[Int64] = []
    for _ in 0..<3 {
      let t1 = @async.now()
      for _ in 0..<inc_rounds {
        ignore(reverse_method_index(index.inherent, index.impls))
      }
      incremental.push(@async.now() - t1)
    }

    let scan = (name : String) => scan_methods_named(resolver, "m", name)
    let idx = (name : String) => {
      resolver.methods_named(home="m", method_name=name)
    }
    let dense_scan : Array[Int64] = []
    let dense_index : Array[Int64] = []
    let sparse_scan : Array[Int64] = []
    let sparse_index : Array[Int64] = []
    let missing_scan : Array[Int64] = []
    let missing_index : Array[Int64] = []
    for _ in 0..<3 {
      dense_scan.push(warm_ms(scan, "m0", scan_iters))
      dense_index.push(warm_ms(idx, "m0", index_iters))
      sparse_scan.push(warm_ms(scan, "sparse", scan_iters))
      sparse_index.push(warm_ms(idx, "sparse", index_iters))
      missing_scan.push(warm_ms(scan, "zzz", scan_iters))
      missing_index.push(warm_ms(idx, "zzz", index_iters))
    }
    println(
      "size=\{types} cold_ms=\{cold_ms} incremental_ms(per \{inc_rounds} builds)=\{ms_list(incremental)}",
    )
    println(
      "  dense:   scan_ms=\{ms_list(dense_scan)} index_ms=\{ms_list(dense_index)}",
    )
    println(
      "  sparse:  scan_ms=\{ms_list(sparse_scan)} index_ms=\{ms_list(sparse_index)}",
    )
    println(
      "  missing: scan_ms=\{ms_list(missing_scan)} index_ms=\{ms_list(missing_index)}",
    )
    // Break-even from measured numbers: the per-build incremental cost divided
    // by the per-query saving of the index over the scan (dense case, last rep).
    let per_build_ms = incremental[2].to_double() / inc_rounds.to_double()
    let scan_per_q = dense_scan[2].to_double() / scan_iters.to_double()
    let index_per_q = dense_index[2].to_double() / index_iters.to_double()
    let saving = scan_per_q - index_per_q
    let break_even = if saving > 0.0 { per_build_ms / saving } else { -1.0 }
    println(
      "  per_query_ms scan=\{scan_per_q} index=\{index_per_q} per_build_ms=\{per_build_ms} break_even_queries=\{break_even}",
    )
  }
  println(
    "backend=native scan_iters=\{scan_iters} index_iters=\{index_iters} memory_overhead=one array per method name + one FnKey per definition",
  )
}
