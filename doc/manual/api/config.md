# config API

## Purpose

`config` reads the parts of `moon.mod` and `moon.pkg` that rille needs, with
`moonbitlang/moon_config`, and gives them in rille's own types: the module
name and source directory, a package's imports, and which files a target
compiles.

## Importing

```moonbit nocheck
import {
  "Luna-Flow/rille/config",
}
```

## Module

### `module_info`, `ModuleInfo`

```mbti
pub fn module_info(String) -> ModuleInfo raise ConfigError
pub struct ModuleInfo {
  name : String
  version : String?
  source_dir : String
}
```

The `name`, `version` and `source` of a `moon.mod` text; `version` is `None`
and `source_dir` is `""` when not written. Raises `Syntax` when the text does not parse and `NoModuleName`
when it has no `name`.

## Package

### `package_config`, `PackageConfig`

```mbti
pub fn package_config(String) -> PackageConfig raise ConfigError
pub struct PackageConfig {
  imports : Map[String, String]
  targets : Map[String, TargetCondition]
  unknown_targets : Array[String]
}
pub fn PackageConfig::includes(Self, String, String) -> Bool
```

`imports` maps each alias (without `@`) of the normal imports to its full
path; an import without an alias gets the last segment of its path. Test and
whitebox imports are left out. `targets` holds the conditions of
`options(targets: ...)`; `unknown_targets` lists, sorted, the files whose
condition has a form rille does not understand. `includes(file, target)`
tells whether `file` is compiled for `target`; a file without a condition,
or with one in `unknown_targets`, always is.

```moonbit
test "imports and targets" {
  let config = @config.package_config(
    "import {\n  \"m/num\" @n,\n}\noptions(\n  targets: { \"a_js.mbt\": [ \"js\" ] },\n)\n",
  )
  assert_eq(config.imports.get("n"), Some("m/num"))
  assert_false(config.includes("a_js.mbt", "native"))
  assert_true(config.includes("b.mbt", "native"))
}
```

### `TargetCondition`

```mbti
pub(all) enum TargetCondition {
  Target(String)
  Not(Array[TargetCondition])
  All(Array[TargetCondition])
  Any(Array[TargetCondition])
}
pub fn TargetCondition::holds(Self, String) -> Bool
```

`["js"]` is `Any([Target("js")])`, `["not", "js"]` is `Not([...])`,
`["and", ...]` is `All`, `["or", ...]` is `Any`. A condition of another form
is recorded in `unknown_targets` instead.

### `is_code_file`

```mbti
pub fn is_code_file(String) -> Bool
```

True for a `.mbt` name not ending in `_test.mbt` or `_wbtest.mbt`.

### `ConfigError`

```mbti
pub suberror ConfigError {
  Syntax(file~ : String, message~ : String)
  NoModuleName
}
```

## Complete public interface

<!-- generated-api-start -->
```mbti
// Generated using `moon info`, DON'T EDIT IT
package "Luna-Flow/rille/config"

import {
  "moonbitlang/core/debug",
}

// Values
pub fn is_code_file(String) -> Bool

pub fn module_info(String) -> ModuleInfo raise ConfigError

pub fn package_config(String) -> PackageConfig raise ConfigError

// Errors
pub suberror ConfigError {
  Syntax(file~ : String, message~ : String)
  NoModuleName
}
pub impl Show for ConfigError

// Types and methods
#derive(Eq, @debug.Debug)
pub struct ModuleInfo {
  name : String
  version : String?
  source_dir : String
}

#derive(@debug.Debug)
pub struct PackageConfig {
  imports : Map[String, String]
  targets : Map[String, TargetCondition]
  unknown_targets : Array[String]
}
pub fn PackageConfig::includes(Self, String, String) -> Bool

#derive(Eq, @debug.Debug)
pub(all) enum TargetCondition {
  Target(String)
  Not(Array[TargetCondition])
  All(Array[TargetCondition])
  Any(Array[TargetCondition])
}
pub fn TargetCondition::holds(Self, String) -> Bool

// Type aliases

// Traits
```
<!-- generated-api-end -->
