// The `rille.inventory/1` document. It is derived from the inventory's
// typed records; the accounting object is computed from them, never copied
// from a counter maintained elsewhere.

///|
fn span_json(span : @source.Span) -> Json {
  let m : Map[String, Json] = Map([])
  m["file"] = Json::string(span.file)
  m["start"] = [
    Json::number(span.start_line.to_double()),
    Json::number(span.start_col.to_double()),
  ]
  m["end"] = [
    Json::number(span.end_line.to_double()),
    Json::number(span.end_col.to_double()),
  ]
  Json::object(m)
}

///|
fn declaration_id_json(id : DeclarationId) -> Json {
  let m : Map[String, Json] = Map([])
  m["package"] = Json::string(id.package_path)
  m["file"] = Json::string(id.file)
  m["kind"] = Json::string(id.kind.name())
  m["owner"] = Json::string(id.owner)
  m["name"] = Json::string(id.name)
  m["start"] = [
    Json::number(id.start_line.to_double()),
    Json::number(id.start_col.to_double()),
  ]
  Json::object(m)
}

///|
fn declaration_json(
  declaration : Declaration,
  source_snapshot : String?,
  target : String,
) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = declaration_id_json(declaration.id)
  m["display"] = Json::string(declaration.id.display_name())
  m["reference"] = Json::string(declaration.id.reference())
  m["canonical"] = Json::string(declaration.id.canonical())
  // The exact, copyable token for `--declaration-id`, bound to the snapshot
  // and target this inventory was read for.
  match source_snapshot {
    Some(snapshot) =>
      m["selector"] = Json::string(
        declaration.id.selector(source_snapshot=snapshot, target~),
      )
    None => ()
  }
  m["span"] = span_json(declaration.span)
  m["has_body"] = Json::boolean(declaration.has_body)
  // Written only for a declaration whose `#cfg` excludes the target or is not
  // understood, so the record of every other declaration is unchanged.
  match declaration.target {
    Included => ()
    Excluded(raw) =>
      m["target_gate"] = Json::object(
        Map([("state", Json::string("excluded")), ("cfg", Json::string(raw))]),
      )
    Unknown(raw) =>
      m["target_gate"] = Json::object(
        Map([("state", Json::string("unknown")), ("cfg", Json::string(raw))]),
      )
  }
  Json::object(m)
}

///|
fn file_json(file : InventoryFile) -> Json {
  let m : Map[String, Json] = Map([])
  m["path"] = Json::string(file.path)
  m["package"] = Json::string(file.package_path)
  m["target"] = match file.target {
    Known => Json::string("known")
    Unknown(file~) =>
      Json::object(
        Map([("state", Json::string("unknown")), ("file", Json::string(file))]),
      )
  }
  m["selected"] = Json::boolean(file.selected)
  match file.exclusion {
    Some(reason) => m["excluded"] = Json::string(reason.text())
    None => ()
  }
  m["readable"] = Json::boolean(file.readable)
  m["digest"] = Json::string(file.digest)
  m["declarations"] = Json::array(
    file.declarations.map(id => Json::string(id.reference())),
  )
  Json::object(m)
}

///|
fn package_json(pkg : InventoryPackage) -> Json {
  let m : Map[String, Json] = Map([])
  m["path"] = Json::string(pkg.path)
  m["status"] = Json::string(pkg.status.text())
  m["reasons"] = Json::array(pkg.reasons.map(Json::string))
  m["files"] = Json::array(pkg.files.map(file_json))
  Json::object(m)
}

///|
fn diagnostic_json(diagnostic : InventoryDiagnostic) -> Json {
  let m : Map[String, Json] = Map([])
  m["kind"] = Json::string(diagnostic.kind.text())
  m["package"] = Json::string(diagnostic.package_path)
  match diagnostic.file {
    Some(file) => m["file"] = Json::string(file)
    None => ()
  }
  match diagnostic.span {
    Some(span) => m["span"] = span_json(span)
    None => ()
  }
  m["message"] = Json::string(diagnostic.message)
  Json::object(m)
}

///|
fn accounting_json(accounting : Accounting) -> Json {
  let m : Map[String, Json] = Map([])
  m["discovered"] = Json::number(accounting.discovered.to_double())
  m["selected"] = Json::number(accounting.selected.to_double())
  m["excluded"] = Json::number(accounting.excluded.to_double())
  m["requested"] = Json::number(accounting.requested.to_double())
  m["complete"] = Json::number(accounting.complete.to_double())
  m["partial"] = Json::number(accounting.partial.to_double())
  m["failed"] = Json::number(accounting.failed.to_double())
  m["not_run"] = Json::number(accounting.not_run.to_double())
  Json::object(m)
}

///|
/// The inventory document. `accounting_violations` is normally empty; a
/// non-empty array names an internal inconsistency rather than hiding it.
pub fn Inventory::to_json(
  self : Inventory,
  source_snapshot~ : String? = None,
) -> Json {
  let m : Map[String, Json] = Map([])
  let accounting = self.accounting()
  m["schema"] = Json::string("rille.inventory/1")
  match source_snapshot {
    Some(snapshot) => m["source_snapshot"] = Json::string(snapshot)
    None => ()
  }
  m["module"] = Json::string(self.module_name)
  m["source"] = Json::string(self.source_dir)
  m["target"] = Json::string(self.target)
  m["packages"] = Json::array(self.packages.map(package_json))
  m["files"] = Json::array(self.files.map(file_json))
  m["declarations"] = Json::array(
    self.declarations.map(d => declaration_json(d, source_snapshot, self.target)),
  )
  m["diagnostics"] = Json::array(self.diagnostics.map(diagnostic_json))
  m["accounting"] = accounting_json(accounting)
  m["accounting_violations"] = Json::array(
    accounting.violations().map(Json::string),
  )
  Json::object(m)
}
