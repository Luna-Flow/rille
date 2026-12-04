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
  /// The target the loader chooses files for, such as `native`.
  target : String
  load : (String) -> PackageSource?
}

///|
/// How a definition is written: part of its exact identity, so a free
/// function, an inherent method and a trait implementation that print the
/// same name are different definitions.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum DefinitionKind {
  Free
  Inherent
  TraitImpl
}

///|
/// The exact identity of one definition: its package (a full path), its
/// module-relative file, how it is written, its owner type (empty for a free
/// function), its name and the start of its span. It is the resolver's view
/// of the inventory's declaration identity, field for field; it never goes
/// through name resolution.
#derive(Eq, Hash, Compare, Debug)
pub(all) struct ExactDefinitionKey {
  package_path : String
  file : String
  kind : DefinitionKind
  owner : String
  name : String
  start_line : Int32
  start_col : Int32
}

///|
/// `name` or `Type::name`, for messages.
pub fn ExactDefinitionKey::display_name(self : ExactDefinitionKey) -> String {
  if self.owner == "" {
    self.name
  } else {
    "\{self.owner}::\{self.name}"
  }
}

///|
/// A function definition found by the resolver.
pub struct Definition {
  key : @graph.FnKey
  /// The exact identity of this definition.
  exact : ExactDefinitionKey
  /// The package the definition is in.
  home : String
  params : Array[@syntax.Binder]
  body : @syntax.Body
  span : @source.Span
  /// Whether the definition's file was chosen by a known target condition.
  target : @graph.TargetChoice
}

///|
pub fn Definition::exact(self : Definition) -> ExactDefinitionKey {
  self.exact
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
  /// `method_name` to every `T::name` key of that method, inherent first and
  /// trait implementations only where no inherent one exists (the same
  /// shadowing as `lookup`), sorted once per bucket. Built once per package.
  mut methods_by_name : Map[String, Array[@graph.FnKey]]
  value_usings : Map[String, (String, String)]
  type_usings : Map[String, (String, String)]
  fields : Map[String, Map[String, @syntax.TypeName]]
  /// Every definition by its exact identity, including those that `lookup`
  /// shadows. Read only by `Resolver::exact`.
  exact : Map[ExactDefinitionKey, Array[Definition]]
  /// The start (file, line, column) of every indexed definition whose target
  /// condition, its file's or its own, is not understood.
  unknown_definitions : Map[(String, Int32, Int32), @graph.TargetChoice]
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
/// The part of a `T::name` key after `::`; `None` for a free function name.
/// This is exactly the domain the old scan matched with `has_suffix("::" +
/// method_name)`: a method name is an identifier, so it never contains `::`,
/// and a key has exactly one `::` between the type and the method.
fn method_suffix(key : String) -> String? {
  match key.find("::") {
    Some(i) => Some(key.clamped_view(start=i + 2).to_owned())
    None => None
  }
}

///|
/// The reverse index `method_name -> sorted keys`, with inherent definitions
/// shadowing trait implementations of the same `T::name`, as `lookup` does.
/// Multiplicity is preserved: each definition pushes its key, so an ambiguous
/// `T::name` contributes one equal key per definition, as the scan did.
fn reverse_method_index(
  inherent : Map[String, Array[Definition]],
  impls : Map[String, Array[Definition]],
) -> Map[String, Array[@graph.FnKey]] {
  let out : Map[String, Array[@graph.FnKey]] = Map([])
  fn push(name : String, defs : Array[Definition]) -> Unit {
    match out.get(name) {
      Some(arr) =>
        for d in defs {
          arr.push(d.key)
        }
      None => out[name] = defs.map(d => d.key)
    }
  }
  for key, defs in inherent {
    match method_suffix(key) {
      Some(name) => push(name, defs)
      None => ()
    }
  }
  for key, defs in impls {
    if !inherent.contains(key) {
      match method_suffix(key) {
        Some(name) => push(name, defs)
        None => ()
      }
    }
  }
  for _, keys in out {
    keys.sort()
  }
  out
}

///|
/// The index of one package for `workspace_target`. A definition whose
/// item-level `#cfg` excludes the target is not indexed at all, so no lookup,
/// exact retrieval or method suggestion can reach it. One whose condition is
/// not understood is kept and marked `Unknown`, like a file whose condition
/// is not understood; so is every definition of such a file, whatever its own
/// `#cfg` says.
fn PackageIndex::build(
  source : PackageSource,
  workspace_target : String,
) -> PackageIndex {
  let index : PackageIndex = {
    path: source.path,
    imports: source.imports,
    inherent: Map([]),
    impls: Map([]),
    methods_by_name: Map([]),
    value_usings: Map([]),
    type_usings: Map([]),
    fields: Map([]),
    exact: Map([]),
    unknown_definitions: Map([]),
  }
  for file in source.files {
    let file_target : @graph.TargetChoice = if source.unknown_target_files.contains(
        file.path,
      ) {
      Unknown(file=file.path)
    } else {
      Known
    }
    for item in @syntax.parse(file).items {
      match item {
        Function(def) => {
          let definition_target : @graph.TargetChoice = match
            def.target_gate.holds(workspace_target) {
            Some(false) => continue
            Some(true) => file_target
            None => Unknown(file=file.path)
          }
          let (local_key, map, kind, owner) = match def.owner {
            Free => (def.name, index.inherent, DefinitionKind::Free, "")
            Inherent(t) =>
              ("\{t.name}::\{def.name}", index.inherent, Inherent, t.name)
            TraitImpl(t) =>
              ("\{t.name}::\{def.name}", index.impls, TraitImpl, t.name)
          }
          let exact : ExactDefinitionKey = {
            package_path: source.path,
            file: def.span.file,
            kind,
            owner,
            name: def.name,
            start_line: def.span.start_line,
            start_col: def.span.start_col,
          }
          let definition : Definition = {
            key: @graph.FnKey::new(source.path, local_key),
            exact,
            home: source.path,
            params: def.params,
            body: def.body,
            span: def.span,
            target: definition_target,
          }
          if definition_target is Unknown(_) {
            index.unknown_definitions[(
              def.span.file,
              def.span.start_line,
              def.span.start_col,
            )] = definition_target
          }
          push_definition(map, local_key, definition)
          match index.exact.get(exact) {
            Some(defs) => defs.push(definition)
            None => index.exact[exact] = [definition]
          }
        }
        // A record or `using` whose `#cfg` excludes the target is not in the
        // indexes, like an excluded function; an unknown condition keeps it.
        Record(target_gate~, ..) if target_gate.holds(workspace_target)
          is Some(false) => ()
        Record(name~, fields~, ..) =>
          index.fields[name] = Map::from_array(fields)
        UsingValue(target_gate~, ..) | UsingType(target_gate~, ..) if target_gate.holds(
            workspace_target,
          )
          is Some(false) => ()
        UsingValue(package_alias~, local_name~, name~, ..) =>
          index.value_usings[local_name] = (package_alias, name)
        UsingType(package_alias~, local_name~, name~, ..) =>
          index.type_usings[local_name] = (package_alias, name)
      }
    }
  }
  index.methods_by_name = reverse_method_index(index.inherent, index.impls)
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
/// The target the resolver's workspace chooses files for, such as `native`.
pub fn Resolver::target(self : Resolver) -> String {
  self.workspace.target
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
          Some(PackageIndex::build(source, self.workspace.target))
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
/// The definition with exactly this identity. This is not name resolution:
/// it never consults the inherent-first shadowing, `using` imports, method
/// suggestions or any first match. An identity that names no definition, or
/// (impossibly for parsed source) more than one, is an error.
pub fn Resolver::exact(
  self : Resolver,
  key : ExactDefinitionKey,
) -> Result[Definition, @graph.Unresolved] {
  let index = match self.package_index(key.package_path) {
    Ok(index) => index
    Err(e) => return Err(e)
  }
  match index.exact.get(key) {
    Some([def]) => Ok(def)
    Some(defs) if defs.length() > 1 =>
      Err(
        Ambiguous(
          name=key.display_name(),
          definitions=defs.map(d => (d.key, d.span)),
        ),
      )
    _ =>
      Err(NoDefinition(name=key.display_name(), package_path=key.package_path))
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
/// The package that defines a written type, and the type's name there: the
/// package of its alias, of a `using @p { type T }`, or its home.
fn Resolver::type_home(
  self : Resolver,
  ty : WrittenType,
) -> Result[(PackageIndex, String), @graph.Unresolved] {
  let home = match self.package_index(ty.home) {
    Ok(index) => index
    Err(e) => return Err(e)
  }
  let (package_alias, type_name) = match ty.name.package_alias {
    Some(a) => (a, ty.name.name)
    None =>
      match home.type_usings.get(ty.name.name) {
        Some(pair) => pair
        None => return Ok((home, ty.name.name))
      }
  }
  match self.imported(home, package_alias) {
    Ok(target) => Ok((target, type_name))
    Err(e) => Err(e)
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
/// not written; sorted. Looked up in the package's reverse method index and
/// returned as a defensive copy of the pre-sorted bucket, so a caller's
/// mutation never changes the index. Expected `O(1 + k)` per query, excluding
/// string hashing, where `k` is the number of returned candidates.
pub fn Resolver::methods_named(
  self : Resolver,
  home~ : String,
  method_name~ : String,
) -> Array[@graph.FnKey] {
  guard self.index(home) is Some(index) else { return [] }
  match index.methods_by_name.get(method_name) {
    Some(keys) => keys.copy()
    None => []
  }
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

///|
/// The target choice of the indexed definition whose span is `span`: `Unknown`
/// when its file's condition or its own `#cfg` is not understood, else
/// `Known`. Only packages read so far are consulted.
pub fn Resolver::definition_target(
  self : Resolver,
  span : @source.Span,
) -> @graph.TargetChoice {
  match self.file_target(file=span.file) {
    Unknown(_) as unknown => return unknown
    Known => ()
  }
  for _, index in self.packages {
    match index {
      Some(index) =>
        match
          index.unknown_definitions.get(
            (span.file, span.start_line, span.start_col),
          ) {
          Some(choice) => return choice
          None => ()
        }
      None => ()
    }
  }
  Known
}
