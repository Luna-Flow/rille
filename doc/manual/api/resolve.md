# resolve API

## Purpose

`resolve` maps the names a call writes to function definitions of the
module. It uses only what the source writes; anything else comes back as an
`@graph.Unresolved` value that says what is missing.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/resolve",
}
```

## Workspaces

### `Workspace`, `PackageSource`

```mbti
pub(all) struct Workspace {
  module_name : String
  target : String
  load : (String) -> PackageSource?
}
pub(all) struct PackageSource {
  path : String
  files : Array[@source.SourceFile]
  imports : Map[String, String]
  unknown_target_files : Array[String]
}
```

`target` is the target the loader chooses files for (`native`, `js`, ...);
a graph drawn from the workspace records it. `load` gives the sources of a
package by its full path, or `None` for a
package outside the module or one that cannot be read. `files` are the
package's code files for the target; `imports` maps aliases to paths;
`unknown_target_files` names the files of `files` whose target condition
rille does not understand (`@config.PackageConfig::unknown_targets`), which
were read for every target. The executable loads from disk; tests pass a
map.

## Resolving

### `Resolver`

```mbti
pub struct Resolver {
  // private fields
}
pub fn Resolver::new(Workspace) -> Self
pub fn Resolver::module_name(Self) -> String
```

A resolver reads each package once, when first needed, and keeps its index;
it has no other state.

### `Resolver::function`, `Resolver::qualified`, `Resolver::type_method`

```mbti
pub fn Resolver::function(Self, home~ : String, name~ : String) -> Result[Definition, @graph.Unresolved]
pub fn Resolver::qualified(Self, home~ : String, package_alias~ : String, name~ : String) -> Result[Definition, @graph.Unresolved]
pub fn Resolver::type_method(Self, WrittenType, method_name~ : String) -> Result[Definition, @graph.Unresolved]
```

`function(home~, name~)` finds `name` (or `Type::name`) as written in the
package `home`: a definition of that package, else a value brought in by
`using`. `qualified(home~, package_alias~, name~)` finds
`@package_alias.name`. `type_method(type, method_name~)` finds `T::name` in the package that defines the
written type `T`, inherent methods before `impl ... for T with name`. The
errors are `NoDefinition`, `Ambiguous` (two or more definitions),
`NotImported`, `OutsideModule` and, for `type_method`, `MissingMethod`.

### `Resolver::field_type`, `Resolver::methods_named`, `Resolver::file_target`, `Resolver::definition_target`

```mbti
pub fn Resolver::field_type(Self, WrittenType, field~ : String) -> WrittenType?
pub fn Resolver::methods_named(Self, home~ : String, method_name~ : String) -> Array[@graph.FnKey]
pub fn Resolver::file_target(Self, file~ : String) -> @graph.TargetChoice
pub fn Resolver::definition_target(Self, @source.Span) -> @graph.TargetChoice
```

`field_type` gives the written type of a field of a record type, if its
declaration writes one. `methods_named(home~, method_name~)` lists every
`T::method_name` of the package, sorted, in expected `O(1 + k)` per query
(excluding string hashing) where `k` is the number of returned candidates:
it is looked up in a reverse method index built once per package, and
returns a defensive copy of the pre-sorted bucket, so a caller's mutation
never changes the index. `file_target(file~)` is
`Unknown(file~)` for a file of a package read so far whose target condition
rille does not understand, else `Known`. `definition_target(span)` is the
target choice of the indexed definition with that span: `Unknown` when its
file's condition or its own `#cfg` is not understood, else `Known`.

### `Definition`, `WrittenType`

```mbti
pub struct Definition {
  key : @graph.FnKey
  home : String
  params : Array[@syntax.Binder]
  body : @syntax.Body
  span : @source.Span
  target : @graph.TargetChoice
}
pub struct WrittenType {
  home : String
  name : @syntax.TypeName
}
pub fn WrittenType::new(home~ : String, name~ : @syntax.TypeName) -> WrittenType
```

Only definitions whose `#cfg` does not exclude the workspace target are
indexed. A definition's `target` is `Unknown` when its file is one of the
package's `unknown_target_files` or its own `#cfg` is not understood. A `WrittenType` is a type name with the package it
is written in, whose imports give its alias.

```moonbit
test "resolve a function and a method" {
  let text = "struct T {}\nfn T::m(self : T) -> Unit { () }\nfn f() -> Unit { () }\n"
  let ws : @resolve.Workspace = {
    module_name: "m",
    target: "native",
    load: path => if path == "m" {
      Some({ path, files: [{ path: "a.mbt", text }], imports: Map([]), unknown_target_files: [] })
    } else {
      None
    },
  }
  let r = @resolve.Resolver::new(ws)
  assert_true(r.function(home="m", name="f") is Ok({ span: { start_line: 3, .. }, .. }))
  let t = @resolve.WrittenType::new(home="m", name={ package_alias: None, name: "T" })
  assert_true(r.type_method(t, method_name="m") is Ok(_))
  assert_true(r.type_method(t, method_name="n") is Err(MissingMethod(..)))
}
```

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/resolve"

import {
  "Luna-Flow/rille/graph",
  "Luna-Flow/rille/source",
  "Luna-Flow/rille/syntax",
  "moonbitlang/core/debug",
}

// Values

// Errors

// Types and methods
pub struct Definition {
  key : @graph.FnKey
  home : String
  params : Array[@syntax.Binder]
  body : @syntax.Body
  span : @source.Span
  target : @graph.TargetChoice
}

#derive(@debug.Debug)
pub(all) struct PackageSource {
  path : String
  files : Array[@source.SourceFile]
  imports : Map[String, String]
  unknown_target_files : Array[String]
}

pub struct Resolver {
  // private fields
}
pub fn Resolver::field_type(Self, WrittenType, field~ : String) -> WrittenType?
pub fn Resolver::file_target(Self, file~ : String) -> @graph.TargetChoice
pub fn Resolver::function(Self, home~ : String, name~ : String) -> Result[Definition, @graph.Unresolved]
pub fn Resolver::methods_named(Self, home~ : String, method_name~ : String) -> Array[@graph.FnKey]
pub fn Resolver::module_name(Self) -> String
pub fn Resolver::new(Workspace) -> Self
pub fn Resolver::qualified(Self, home~ : String, package_alias~ : String, name~ : String) -> Result[Definition, @graph.Unresolved]
pub fn Resolver::type_method(Self, WrittenType, method_name~ : String) -> Result[Definition, @graph.Unresolved]

pub(all) struct Workspace {
  module_name : String
  target : String
  load : (String) -> PackageSource?
}

#derive(Eq, @debug.Debug)
pub struct WrittenType {
  home : String
  name : @syntax.TypeName
}
pub fn WrittenType::new(home~ : String, name~ : @syntax.TypeName) -> Self

// Type aliases

// Traits
```
<!-- generated-api-end -->
