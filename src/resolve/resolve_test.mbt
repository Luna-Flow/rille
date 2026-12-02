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
/// A source file with `count` types, each with one method named `m`.
fn many_methods(count : Int32) -> String {
  let buf = StringBuilder()
  for i in 0..<count {
    buf.write_string("struct T\{i} {}\n")
    buf.write_string("fn T\{i}::m(self : T\{i}) -> Int { \{i} }\n")
  }
  buf.to_string()
}

///|
#skip("micro-benchmark: run with --include-skipped")
test "reverse-index build and cached-query cost" {
  let resolver = @resolve.Resolver::new(
    bench_workspace([("m", [("a.mbt", many_methods(200))], [])]),
  )
  let t0 = @async.now()
  ignore(resolver.methods_named(home="m", method_name="m"))
  let t1 = @async.now()
  for _ in 0..<10000 {
    ignore(resolver.methods_named(home="m", method_name="m"))
  }
  let t2 = @async.now()
  println(
    "reverse-index: build+first query \{t1 - t0} ms, 10000 cached queries \{t2 - t1} ms",
  )
}
