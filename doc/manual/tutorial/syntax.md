# syntax tutorial

| I want to | Use |
| --- | --- |
| know whether a file parses | `diagnostics(file).length() == 0` |
| show where it fails | `Diagnostic::span`, `Diagnostic::message` |
| check a whole source tree | `rille parse <dir>...` |

## Quick start

```moonbit
test "where a file breaks" {
  let file : @source.SourceFile = { path: "b.mbt", text: "fn f( -> Int { 1 }\n" }
  let reports = @syntax.diagnostics(file)
  assert_true(reports.length() > 0)
  assert_eq(reports[0].span.start_line, 1)
}
```

## Everyday tasks

### Check a source tree

```bash
moon build --target native --release src/cmd/rille
_build/native/release/build/cmd/rille/rille.exe parse ../floating/library/src ../floating/tooling/src
```

prints one line per failing file and the totals:

```text
files 770 parsed 770 failed 0 (rate 100.0 %)
```

## Common pitfalls

- A file "parses" only when the parser reports nothing at all; a warning of
  the parser counts as a failure.

## Next steps

The [design](../design/syntax.md) explains why the parser stays inside this
package.
