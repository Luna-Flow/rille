///|
// oracle: A (hand-written moon.pkg and the conditions read from its text)
test "imports and target conditions" {
  let config = @config.package_config(
    (
      #|import {
      #|  "m/num",
      #|  "m/other" @o,
      #|}
      #|import { "m/t" } for "test"
      #|options(
      #|  targets: {
      #|    "a_js.mbt": [ "js" ],
      #|    "a_nonjs.mbt": [ "not", "js" ],
      #|    "b.mbt": [ "or", [ "wasm" ], [ "wasm-gc" ] ],
      #|    "c.mbt": [ "and", [ "not", "js" ], [ "not", "wasm" ] ],
      #|    "e.mbt": { "js": true },
      #|    "f.mbt": [ "not", 3 ],
      #|  },
      #|)
    ),
  )
  debug_inspect(
    config.imports,
    content=(
      #|{ "num": "m/num", "o": "m/other" }
    ),
  )
  assert_true(config.includes("a_js.mbt", "js"))
  assert_false(config.includes("a_js.mbt", "native"))
  assert_true(config.includes("a_nonjs.mbt", "native"))
  assert_false(config.includes("a_nonjs.mbt", "js"))
  assert_true(config.includes("b.mbt", "wasm-gc"))
  assert_false(config.includes("b.mbt", "native"))
  assert_true(config.includes("c.mbt", "native"))
  assert_false(config.includes("c.mbt", "wasm"))
  assert_true(config.includes("d.mbt", "native"))
  // A map and a number are not conditions rille understands: recorded, and
  // the files are taken for every target.
  inspect(config.unknown_targets.join(" "), content="e.mbt f.mbt")
  assert_true(config.includes("e.mbt", "native"))
  assert_true(config.includes("f.mbt", "js"))
}

///|
// oracle: A (hand-written file names)
test "code files" {
  assert_true(@config.is_code_file("a.mbt"))
  assert_false(@config.is_code_file("a_test.mbt"))
  assert_false(@config.is_code_file("a_wbtest.mbt"))
  assert_false(@config.is_code_file("README.mbt.md"))
}

///|
// oracle: A (hand-written moon.mod texts)
test "module info" {
  let info = @config.module_info(
    "name = \"Luna-Flow/floating\"\nversion = \"0.12.0\"\nsource = \"src\"\n",
  )
  assert_eq(info.name, "Luna-Flow/floating")
  assert_eq(info.version, Some("0.12.0"))
  assert_eq(info.source_dir, "src")
  let bare = @config.module_info("name = \"a/b\"\n")
  assert_eq(bare.source_dir, "")
  assert_eq(bare.version, None)
  let missing = try @config.module_info("version = \"1\"\n") catch {
    e => Err(e)
  } noraise {
    _ => Ok(())
  }
  assert_true(missing is Err(NoModuleName))
}
