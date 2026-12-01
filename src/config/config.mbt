// What rille reads from `moon.mod` and `moon.pkg`, through
// `moonbitlang/moon_config`, in rille's own types.

///|
/// Reading a configuration file failed.
pub suberror ConfigError {
  /// The file does not parse; the first report.
  Syntax(file~ : String, message~ : String)
  /// `moon.mod` has no `name`.
  NoModuleName
}

///|
pub impl Show for ConfigError with fn output(self, logger) {
  match self {
    Syntax(file~, message~) => logger.write_string("\{file}: \{message}")
    NoModuleName => logger.write_string("moon.mod: no name")
  }
}

///|
/// The name, version and source directory of a module.
#derive(Eq, Debug)
pub struct ModuleInfo {
  name : String
  /// The `version` of `moon.mod`; `None` when not written.
  version : String?
  /// The `source` of `moon.mod`; `""` when not written.
  source_dir : String
}

///|
/// Reads the `name`, `version` and `source` of a `moon.mod`.
pub fn module_info(moon_mod : String) -> ModuleInfo raise ConfigError {
  let result = @moon_config.parse_moon_mod(moon_mod, validate=false)
  if result.diagnostics.errors is [first, ..] {
    raise Syntax(file="moon.mod", message=first.msg)
  }
  let mut name = None
  let mut version = None
  let mut source_dir = ""
  for statement in result.ast.0 {
    match statement {
      Assign({ key: "name", value: String(str~, ..), .. }) => name = Some(str)
      Assign({ key: "version", value: String(str~, ..), .. }) =>
        version = Some(str)
      Assign({ key: "source", value: String(str~, ..), .. }) => source_dir = str
      _ => ()
    }
  }
  guard name is Some(name) else { raise NoModuleName }
  { name, version, source_dir, }
}

///|
/// A target condition of `options(targets: ...)`.
#derive(Eq, Debug)
pub(all) enum TargetCondition {
  /// A target name: `"js"`, `"native"`, `"wasm-gc"`, ...
  Target(String)
  /// `["not", c...]`: none holds.
  Not(Array[TargetCondition])
  /// `["and", c...]`: all hold.
  All(Array[TargetCondition])
  /// `["or", c...]` or a plain list: one holds.
  Any(Array[TargetCondition])
}

///|
/// Whether the condition holds for `target`.
pub fn TargetCondition::holds(self : TargetCondition, target : String) -> Bool {
  match self {
    Target(name) => name == target
    Not(conditions) => !conditions.iter().any(c => c.holds(target))
    All(conditions) => conditions.iter().all(c => c.holds(target))
    Any(conditions) => conditions.iter().any(c => c.holds(target))
  }
}

///|
fn condition_of(expr : @moon_config.Expr) -> TargetCondition? {
  match expr {
    String(str~, ..) => Some(Target(str))
    Array(items~, ..) => {
      let (make, rest) : (
        (Array[TargetCondition]) -> TargetCondition,
        ArrayView[@moon_config.Expr],
      ) = match items[:] {
        [String(str="not", ..), .. rest] => (cs => Not(cs), rest)
        [String(str="and", ..), .. rest] => (cs => All(cs), rest)
        [String(str="or", ..), .. rest] => (cs => Any(cs), rest)
        all => (cs => Any(cs), all)
      }
      let conditions = []
      for item in rest {
        match condition_of(item) {
          Some(c) => conditions.push(c)
          None => return None
        }
      }
      Some(make(conditions))
    }
    _ => None
  }
}

///|
/// The parts of a `moon.pkg` that rille uses.
#derive(Debug)
pub struct PackageConfig {
  /// Alias (without `@`) to full package path, for the normal imports. An
  /// import without an alias gets the last segment of its path.
  imports : Map[String, String]
  /// File name to its target condition.
  targets : Map[String, TargetCondition]
  /// Files whose target condition has a form rille does not understand,
  /// sorted. They are taken for every target, and callers can say so.
  unknown_targets : Array[String]
}

///|
fn last_segment(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path.clamped_view(start=i + 1).to_owned()
    None => path
  }
}

///|
/// Reads the normal imports and the target conditions of a `moon.pkg`. A
/// target condition rille does not understand is recorded in
/// `unknown_targets`, and the file is taken for every target.
pub fn package_config(moon_pkg : String) -> PackageConfig raise ConfigError {
  let result = @moon_config.parse_moon_pkg(moon_pkg, validate=false)
  if result.diagnostics.errors is [first, ..] {
    raise Syntax(file="moon.pkg", message=first.msg)
  }
  let imports = Map([])
  for statement in result.ast.0 {
    if statement is Import(items~, kind=Normal, ..) {
      for item in items {
        let alias_ = match item.alias_ {
          Some((a, _)) =>
            if a.has_prefix("@") {
              a.clamped_view(start=1).to_owned()
            } else {
              a
            }
          None => last_segment(item.path)
        }
        imports[alias_] = item.path
      }
    }
  }
  let targets = Map([])
  let unknown_targets = []
  if @moon_config.find_field_in_options(result.ast, "targets")
    is Some(Map(fields~, ..)) {
    for field in fields {
      match condition_of(field.value) {
        Some(c) => targets[field.key] = c
        None => unknown_targets.push(field.key)
      }
    }
  }
  unknown_targets.sort()
  { imports, targets, unknown_targets, }
}

///|
/// Whether `file` is compiled for `target`: a file with no condition, or
/// with one in `unknown_targets`, is.
pub fn PackageConfig::includes(
  self : PackageConfig,
  file : String,
  target : String,
) -> Bool {
  match self.targets.get(file) {
    Some(condition) => condition.holds(target)
    None => true
  }
}

///|
/// Whether a file name is package code: a `.mbt` file whose name does not
/// end in `_test.mbt` or `_wbtest.mbt`.
pub fn is_code_file(name : String) -> Bool {
  name.has_suffix(".mbt") &&
  !name.has_suffix("_test.mbt") &&
  !name.has_suffix("_wbtest.mbt")
}
