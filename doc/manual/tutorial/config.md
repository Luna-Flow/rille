# config tutorial

| I want to | Use |
| --- | --- |
| know a module's name, version and source directory | `module_info` |
| map `@alias` to a package path | `package_config(...).imports` |
| choose the files a target compiles | `PackageConfig::includes` with `is_code_file` |

## Quick start

```moonbit
test "the files of a package for native" {
  let config = @config.package_config(
    "options(\n  targets: { \"a_js.mbt\": [ \"js\" ], \"a_nonjs.mbt\": [ \"not\", \"js\" ] },\n)\n",
  )
  let files = ["a.mbt", "a_js.mbt", "a_nonjs.mbt", "a_test.mbt"]
  inspect(
    files.filter(f => @config.is_code_file(f) && config.includes(f, "native")).join(" "),
    content="a.mbt a_nonjs.mbt",
  )
}
```

## Common pitfalls

- `llvm` is a target name of its own: a file marked `["llvm"]` is not taken
  for `native`.
- Only `moon.mod` and `moon.pkg` are read; the old `.json` manifests are not.

## Next steps

The [command line](cmd/rille.md) uses this package to read a module from
disk.
