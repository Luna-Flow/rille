// Names to definitions. Only what the source writes is used; anything else
// is an `@graph.Unresolved` value saying what is missing.

///|
/// The sources of one package, as a loader hands them to rille.
#derive(Debug)
pub(all) struct PackageSource {
  /// Full package path, e.g. `Luna-Flow/floating/interval`.
  path : String
  /// The package's code files (no test files), already chosen for the
  /// target.
  files : Array[@source.SourceFile]
  /// Alias (without `@`) to full package path.
  imports : Map[String, String]
  /// Paths of the files in `files` whose target condition rille does not
  /// understand (see `@config.PackageConfig::unknown_targets`).
  unknown_target_files : Array[String]
}

///|
/// Where packages come from: a full package path to its sources, or `None`
/// for a package outside the module or one that cannot be read.
pub(all) struct Workspace {
  module_name : String
  load : (String) -> PackageSource?
}

///|
/// A function definition found by the resolver.
pub struct Definition {
  key : @graph.FnKey
  /// The package the definition is in.
  home : String
  params : Array[@syntax.Binder]
  body : @syntax.Body
  span : @source.Span
  /// Whether the definition's file was chosen by a known target condition.
  target : @graph.TargetChoice
}

///|
/// A type written in the package `home` (whose imports give its aliases).
#derive(Eq, Debug)
pub struct WrittenType {
  home : String
  name : @syntax.TypeName
}

///|
pub fn WrittenType::new(
  home~ : String,
  name~ : @syntax.TypeName,
) -> WrittenType {
  { home, name, }
}

///|
priv struct PackageIndex {
  path : String
  imports : Map[String, String]
  /// `name` and `Type::name` of inherent definitions.
  inherent : Map[String, Array[Definition]]
  /// `Type::name` of trait implementations.
  impls : Map[String, Array[Definition]]
  value_usings : Map[String, (String, String)]
  type_usings : Map[String, (String, String)]
  fields : Map[String, Map[String, @syntax.TypeName]]
}

///|
fn push_definition(
  map : Map[String, Array[Definition]],
  local_key : String,
  def : Definition,
) -> Unit {
  match map.get(local_key) {
    Some(defs) => defs.push(def)
    None => map[local_key] = [def]
  }
}

///|
fn PackageIndex::build(source : PackageSource) -> PackageIndex {
  let index : PackageIndex = {
    path: source.path,
    imports: source.imports,
    inherent: Map([]),
    impls: Map([]),
    value_usings: Map([]),
    type_usings: Map([]),
    fields: Map([]),
  }
  for file in source.files {
    let target : @graph.TargetChoice = if source.unknown_target_files.contains(
        file.path,
      ) {
      Unknown(file=file.path)
    } else {
      Known
    }
    for item in @syntax.parse(file).items {
      match item {
        Function(def) => {
          let (local_key, map) = match def.owner {
            Free => (def.name, index.inherent)
            Inherent(t) => ("\{t.name}::\{def.name}", index.inherent)
            TraitImpl(t) => ("\{t.name}::\{def.name}", index.impls)
          }
          push_definition(map, local_key, {
            key: @graph.FnKey::new(source.path, local_key),
            home: source.path,
            params: def.params,
            body: def.body,
            span: def.span,
            target,
          })
        }
        Record(name~, fields~) => index.fields[name] = Map::from_array(fields)
        UsingValue(package_alias~, local_name~, name~) =>
          index.value_usings[local_name] = (package_alias, name)
        UsingType(package_alias~, local_name~, name~) =>
          index.type_usings[local_name] = (package_alias, name)
      }
    }
  }
  index
}

///|
/// Inherent definitions first; trait implementations only when there is no
/// inherent one.
fn PackageIndex::lookup(
  self : PackageIndex,
  local_key : String,
) -> Array[Definition] {
  match self.inherent.get(local_key) {
    Some(defs) => defs
    None => self.impls.get(local_key).unwrap_or([])
  }
}

///|
/// Resolves names in a workspace. It reads each package once, when first
/// needed, and keeps it (with the files of unknown target condition); it
/// holds no other state.
pub struct Resolver {
  priv workspace : Workspace
  priv packages : Map[String, PackageIndex?]
  /// Files with an unknown target condition, of the packages read so far.
  priv unknown_target_files : Map[String, Unit]
}

///|
pub fn Resolver::new(workspace : Workspace) -> Resolver {
  { workspace, packages: Map([]), unknown_target_files: Map([]), }
}

///|
/// The module name of the workspace.
pub fn Resolver::module_name(self : Resolver) -> String {
  self.workspace.module_name
}

///|
fn Resolver::index(self : Resolver, path : String) -> PackageIndex? {
  match self.packages.get(path) {
    Some(index) => index
    None => {
      let index = match (self.workspace.load)(path) {
        Some(source) => {
          for file in source.unknown_target_files {
            self.unknown_target_files[file] = ()
          }
          Some(PackageIndex::build(source))
        }
        None => None
      }
      self.packages[path] = index
      index
    }
  }
}

///|
fn Resolver::package_index(
  self : Resolver,
  path : String,
) -> Result[PackageIndex, @graph.Unresolved] {
  match self.index(path) {
    Some(index) => Ok(index)
    None => Err(OutsideModule(package_path=path))
  }
}

///|
fn one(
  defs : Array[Definition],
  name : String,
  package_path : String,
) -> Result[Definition, @graph.Unresolved] {
  match defs {
    [def] => Ok(def)
    [] => Err(NoDefinition(name~, package_path~))
    _ => Err(Ambiguous(name~, definitions=defs.map(d => (d.key, d.span))))
  }
}

///|
/// The package an alias of `home` imports.
fn Resolver::imported(
  self : Resolver,
  home : PackageIndex,
  package_alias : String,
) -> Result[PackageIndex, @graph.Unresolved] {
  match home.imports.get(package_alias) {
    Some(path) => self.package_index(path)
    None => Err(NotImported(package_alias~, package_path=home.path))
  }
}

///|
/// `name` (a function, or `Type::name`) as written in the package `home`:
/// a definition of the package, else a value brought in by `using`.
pub fn Resolver::function(
  self : Resolver,
  home~ : String,
  name~ : String,
) -> Result[Definition, @graph.Unresolved] {
  let index = match self.package_index(home) {
    Ok(index) => index
    Err(e) => return Err(e)
  }
  let defs = index.lookup(name)
  if defs.length() > 0 {
    return one(defs, name, home)
  }
  match index.value_usings.get(name) {
    Some((package_alias, original)) =>
      self.qualified(home~, package_alias~, name=original)
    None => Err(NoDefinition(name~, package_path=home))
  }
}

///|
/// Whether `name` is defined in, or brought into, the package `home`.
pub fn Resolver::defines(
  self : Resolver,
  home~ : String,
  name~ : String,
) -> Bool {
  match self.index(home) {
    Some(index) =>
      index.lookup(name).length() > 0 || index.value_usings.contains(name)
    None => false
  }
}

///|
/// `@alias.name` as written in the package `home`.
pub fn Resolver::qualified(
  self : Resolver,
  home~ : String,
  package_alias~ : String,
  name~ : String,
) -> Result[Definition, @graph.Unresolved] {
  let target = match self.package_index(home) {
    Ok(index) =>
      match self.imported(index, package_alias) {
        Ok(target) => target
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  one(target.lookup(name), name, target.path)
}

///|
/// The package that defines a written type, and the type's name there.
fn Resolver::type_home(
  self : Resolver,
  ty : WrittenType,
) -> Result[(PackageIndex, String), @graph.Unresolved] {
  let home = match self.package_index(ty.home) {
    Ok(index) => index
    Err(e) => return Err(e)
  }
  let (package_alias, type_name) = match ty.name.package_alias {
    Some(a) => (Some(a), ty.name.name)
    None =>
      match home.type_usings.get(ty.name.name) {
        Some((a, original)) => (Some(a), original)
        None => (None, ty.name.name)
      }
  }
  match package_alias {
    None => Ok((home, type_name))
    Some(a) =>
      match self.imported(home, a) {
        Ok(target) => Ok((target, type_name))
        Err(e) => Err(e)
      }
  }
}

///|
/// The method `method_name` of a written type: `T::m` in the package that
/// defines `T`.
pub fn Resolver::type_method(
  self : Resolver,
  ty : WrittenType,
  method_name~ : String,
) -> Result[Definition, @graph.Unresolved] {
  match self.type_home(ty) {
    Ok((index, type_name)) => {
      let key = "\{type_name}::\{method_name}"
      match index.lookup(key) {
        [] =>
          Err(MissingMethod(type_name~, method_name~, package_path=index.path))
        defs => one(defs, key, index.path)
      }
    }
    Err(e) => Err(e)
  }
}

///|
/// The written type of the field `field` of a written record type.
pub fn Resolver::field_type(
  self : Resolver,
  ty : WrittenType,
  field~ : String,
) -> WrittenType? {
  match self.type_home(ty) {
    Ok((index, type_name)) =>
      match index.fields.get(type_name) {
        Some(fields) =>
          match fields.get(field) {
            Some(name) => Some({ home: index.path, name, })
            None => None
          }
        None => None
      }
    Err(_) => None
  }
}

///|
/// Every `T::name` of the package `home`, for a call whose receiver type is
/// not written; sorted.
pub fn Resolver::methods_named(
  self : Resolver,
  home~ : String,
  method_name~ : String,
) -> Array[@graph.FnKey] {
  guard self.index(home) is Some(index) else { return [] }
  let suffix = "::" + method_name
  let out = []
  for key, defs in index.inherent {
    if key.has_suffix(suffix) {
      for d in defs {
        out.push(d.key)
      }
    }
  }
  for key, defs in index.impls {
    if key.has_suffix(suffix) && !index.inherent.contains(key) {
      for d in defs {
        out.push(d.key)
      }
    }
  }
  out.sort()
  out
}

///|
/// Whether a file (by its path in spans) of a package read so far has a
/// target condition rille does not understand.
pub fn Resolver::file_target(
  self : Resolver,
  file~ : String,
) -> @graph.TargetChoice {
  if self.unknown_target_files.contains(file) {
    Unknown(file~)
  } else {
    Known
  }
}
