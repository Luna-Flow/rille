// The exit status of each kind of failure, on fixture modules in
// `testdata/cli` (tests run from the module root on every target).

///|
fn status_of(args : Array[String]) -> (Int32, String) {
  try run(args[:]) catch {
    e => (e.exit_status(), e.message())
  } noraise {
    output => (0, output)
  }
}

///|
// oracle: A (exit statuses and fixtures written by hand)
test "success and help exit 0" {
  let (status, output) = status_of([
    "graph", "--module", "testdata/cli/ok", "--entry", "f", "--format", "tests",
  ])
  assert_eq(status, 0)
  // the first line names the producer; the commit of the module is the one
  // of the checkout the tests run in
  let lines = output.split("\n").map(l => l.to_owned()).collect()
  assert_true(lines[0].has_prefix("# \{version_text()}; module t/ok (commit "))
  assert_true(
    lines[0].has_suffix("); package t/ok; entry f; depth 1; target native"),
  )
  inspect(lines[1:].join("\n"), content="T1\tif\tsrc/a.mbt:3\tx > 0\tf\n")
  // the width of the human formats
  let cut = status_of([
      "graph", "--module", "testdata/cli/ok", "--entry", "f", "--format", "tests",
      "--width", "3",
    ]).1
  assert_true(cut.has_suffix("\nT1\tif\tsrc/a.mbt:3\tx >...\tf\n"))
  assert_eq(status_of(["help"]).0, 0)
  assert_eq(status_of(["version"]), (0, version_text() + "\n"))
  assert_eq(status_of(["--version"]), (0, version_text() + "\n"))
  assert_eq(
    status_of(["parse", "testdata/cli/ok/src"]).1,
    "files 2 parsed 2 failed 0 (rate 100.0 %)\n",
  )
}

///|
// oracle: A
test "usage errors exit 2" {
  assert_eq(status_of(["graph", "--entry", "f"]).0, 2)
  assert_eq(status_of(["frobnicate"]).0, 2)
  assert_eq(status_of(["parse"]).0, 2)
}

///|
// oracle: A
test "unreadable input exits 3" {
  let (status, message) = status_of([
    "graph", "--module", "testdata/cli/missing", "--entry", "f",
  ])
  assert_eq(status, 3)
  assert_true(message.has_prefix("cannot read testdata/cli/missing/moon.mod"))
  // moon.mod is there, the entry's package directory is not
  let (status, message) = status_of([
    "graph", "--module", "testdata/cli/no_pkg", "--entry", "f",
  ])
  assert_eq(status, 3)
  assert_true(
    message.has_prefix("cannot read testdata/cli/no_pkg/src/moon.pkg"),
  )
  assert_eq(status_of(["parse", "testdata/cli/missing"]).0, 3)
}

///|
// oracle: A
test "broken configuration and sources exit 4" {
  assert_eq(
    status_of(["graph", "--module", "testdata/cli/bad_mod", "--entry", "f"]).0,
    4,
  )
  let (status, message) = status_of([
    "graph", "--module", "testdata/cli/no_name", "--entry", "f",
  ])
  assert_eq(status, 4)
  inspect(message, content="testdata/cli/no_name/moon.mod: moon.mod: no name")
  assert_eq(
    status_of(["graph", "--module", "testdata/cli/bad_pkg", "--entry", "f"]).0,
    4,
  )
  let (status, report) = status_of(["parse", "testdata/cli/broken_source"])
  assert_eq(status, 4)
  assert_true(report.has_suffix("files 1 parsed 0 failed 1 (rate 0.0 %)"))
}

///|
// oracle: A
test "an entry that cannot be drawn exits 5" {
  let entry = (name : String) => {
    let (status, message) = status_of([
      "graph", "--module", "testdata/cli/ok", "--entry", name,
    ])
    "\{status}: \{message}"
  }
  inspect(entry("nowhere"), content="5: no definition of `nowhere` in t/ok")
  inspect(entry("twice"), content="5: 2 definitions of `twice`")
  inspect(entry("stub"), content="5: t/ok::stub is an extern stub")
  inspect(
    entry("method"),
    content="5: no definition of `method` in t/ok; did you mean `S::method`?",
  )
  assert_eq(
    status_of([
      "graph", "--module", "testdata/cli/ok", "--package", "nope", "--entry", "f",
    ]).0,
    3,
  )
}

///|
// oracle: A (the statuses as documented)
test "exit statuses" {
  let errors : Array[CliError] = [
    Internal(""),
    Usage(""),
    Unreadable(""),
    Invalid(""),
    SourceErrors(""),
    Entry(""),
  ]
  inspect(
    errors.map(e => e.exit_status().to_string()).join(" "),
    content="1 2 3 4 4 5",
  )
}
