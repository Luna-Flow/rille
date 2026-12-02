// Public-API micro-benchmark for the reverse method index: the cold build
// (first query) and cached queries over a package with many methods. Skipped:
// run with `moon test --include-skipped --filter "reverse-index"`.

///|
fn bench_workspace(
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
/// Times `iters` queries of `name` with `lookup`, returning elapsed ms.
fn time_queries(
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
#skip("micro-benchmark: run with --include-skipped")
test "reverse-index vs linear-scan benchmark" {
  let iters = 2000
  for types in [50, 200, 800] {
    let resolver = @resolve.Resolver::new(
      bench_workspace([("m", [("a.mbt", bench_source(types, 2))], [])]),
    )
    // Cold construction: the first query builds the index.
    let t0 = @async.now()
    ignore(resolver.methods_named(home="m", method_name="m0"))
    let cold_build_ms = @async.now() - t0

    let scan = (name : String) => {
      resolver.methods_named_scan(home="m", method_name=name)
    }
    let index = (name : String) => {
      resolver.methods_named(home="m", method_name=name)
    }

    // Warm queries, three repetitions; report the last set.
    let mut dense_scan = 0L
    let mut dense_index = 0L
    let mut sparse_scan = 0L
    let mut sparse_index = 0L
    let mut missing_scan = 0L
    let mut missing_index = 0L
    for _ in 0..<3 {
      dense_scan = time_queries(scan, "m0", iters)
      dense_index = time_queries(index, "m0", iters)
      sparse_scan = time_queries(scan, "sparse", iters)
      sparse_index = time_queries(index, "sparse", iters)
      missing_scan = time_queries(scan, "zzz", iters)
      missing_index = time_queries(index, "zzz", iters)
    }
    println(
      "size=\{types} cold_build_ms=\{cold_build_ms} dense(scan=\{dense_scan},index=\{dense_index}) sparse(scan=\{sparse_scan},index=\{sparse_index}) missing(scan=\{missing_scan},index=\{missing_index})",
    )
  }
  println(
    "backend=native iters=\{iters} memory_overhead=O(total method defs) references break_even=~1 query",
  )
}
