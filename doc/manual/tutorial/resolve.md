# resolve tutorial

| I want to | Use |
| --- | --- |
| give rille the packages of a module | `Workspace` with a `load` function |
| find what `f(...)` calls | `Resolver::function(home~, name~)` |
| find what `@p.f(...)` calls | `Resolver::qualified` |
| find what `x.m(...)` calls when `x : T` is written | `Resolver::type_method` |

## Quick start

```moonbit
test "a call into another package" {
  let files : Map[String, @resolve.PackageSource] = {
    "m": { path: "m", files: [{ path: "a.mbt", text: "fn f() -> Unit { @num.g() }\n" }], imports: { "num": "m/num" }, unknown_target_files: [] },
    "m/num": { path: "m/num", files: [{ path: "num.mbt", text: "pub fn g() -> Unit { () }\n" }], imports: Map([]), unknown_target_files: [] },
  }
  let r = @resolve.Resolver::new({ module_name: "m", target: "native", load: path => files.get(path) })
  assert_true(r.qualified(home="m", package_alias="num", name="g") is Ok({ home: "m/num", .. }))
  assert_true(r.qualified(home="m", package_alias="other", name="g") is Err(NotImported(..)))
}
```

## Common pitfalls

- A name defined in two files that are both compiled for the target is
  `Ambiguous`: choose the target before loading (`PackageConfig::includes`).
- `Int::max`, `Array::push` and other types of `core` are outside the
  module: `MissingMethod` or `OutsideModule`.

## Next steps

The [walk](walk.md) uses the resolver for every call it meets.
