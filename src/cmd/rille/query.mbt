// The inventory and scan commands. Both use the same pure repository built
// once at the executable boundary; the scan creates one resolver and reuses
// it for every entry.

///|
fn producer_json(producer : @graph.Producer) -> Json {
  let m : Map[String, Json] = Map([])
  m["name"] = Json::string(producer.name)
  m["version"] = Json::string(producer.version)
  match producer.commit {
    Known(hash) => m["commit"] = Json::string(hash)
    Unknown(reason~) => {
      m["commit"] = Json::null()
      m["commit_unknown"] = Json::string(reason)
    }
  }
  match producer.module_commit {
    Known(hash) => m["module_commit"] = Json::string(hash)
    Unknown(reason~) => {
      m["module_commit"] = Json::null()
      m["module_commit_unknown"] = Json::string(reason)
    }
  }
  Json::object(m)
}

///|
/// `rille inventory`: one `rille.inventory/1` document with the producer, or
/// the bounded `rille.inventory-summary/1` object.
fn run_inventory(
  module_root : String,
  target : String,
  packages : Array[String],
  format : String,
) -> String raise CliError {
  if format == "summary" {
    return inventory_summary(module_root, target, packages) + "\n"
  }
  let repository = repository_from_disk(module_root, target)
  let inventory = @inventory.Inventory::build(repository)
  let document = match
    inventory.to_json(source_snapshot=Some(repository.inputs().id())) {
    Json::Object(m) => {
      m["producer"] = producer_json(producer(module_root))
      Json::object(m)
    }
    other => other
  }
  document.stringify(indent=2) + "\n"
}

///|
/// Counts of a string field, sorted by key.
fn count_values(values : Array[String]) -> Json {
  let counts : Map[String, Int32] = Map([])
  for value in values {
    counts[value] = counts.get(value).unwrap_or(0) + 1
  }
  let keys : Array[String] = counts.keys().collect()
  keys.sort()
  let m : Map[String, Json] = Map([])
  for key in keys {
    m[key] = Json::number(counts.get(key).unwrap_or(0).to_double())
  }
  Json::object(m)
}

///|
/// `rille.inventory-summary/1`: counts only, for a selected scope. An unknown
/// or ambiguous package selector is a usage error, never a silent empty scope.
fn inventory_summary(
  module_root : String,
  target : String,
  packages : Array[String],
) -> String raise CliError {
  let repository = repository_from_disk(module_root, target)
  let inventory = @inventory.Inventory::build(repository)
  let selection = @inventory.Selection::new(packages~, files=[], entries=[])
  let scope = inventory.select(selection) catch { e => raise Usage("\{e}") }
  let scope_packages : Array[String] = scope.packages().collect()
  let scope_files : Array[String] = scope.files().collect()
  let files = inventory.file_list()
  let mut selected_files = 0
  let mut selected_declarations = 0
  let mut excluded_files = 0
  let excluded_reasons : Array[String] = []
  for file in files {
    if file.selected {
      if scope_files.contains(file.path) {
        selected_files += 1
        selected_declarations += file.declarations.length()
      }
    } else {
      excluded_files += 1
      excluded_reasons.push(
        match file.exclusion {
          Some(reason) => reason.text()
          None => "unknown"
        },
      )
    }
  }
  let accounting = inventory.accounting()
  let diagnostics = inventory.diagnostic_list()
  let diagnostic_kinds = diagnostics.map(d => d.kind().text())
  let inputs = repository.inputs()
  let discovery_complete = inputs.discovery_complete()
  let scope_json : Map[String, Json] = Map([])
  scope_json["packages"] = Json::array(scope_packages.map(Json::string))
  scope_json["file_count"] = Json::number(selected_files.to_double())
  scope_json["declaration_count"] = Json::number(
    selected_declarations.to_double(),
  )
  let selected_json : Map[String, Json] = Map([])
  selected_json["packages"] = Json::number(scope_packages.length().to_double())
  selected_json["files"] = Json::number(selected_files.to_double())
  selected_json["declarations"] = Json::number(
    selected_declarations.to_double(),
  )
  let excluded_json : Map[String, Json] = Map([])
  excluded_json["files"] = Json::number(excluded_files.to_double())
  excluded_json["by_reason"] = count_values(excluded_reasons)
  let accounting_json : Map[String, Json] = Map([])
  accounting_json["discovered"] = Json::number(
    accounting.discovered.to_double(),
  )
  accounting_json["selected"] = Json::number(accounting.selected.to_double())
  accounting_json["excluded"] = Json::number(accounting.excluded.to_double())
  accounting_json["requested"] = Json::number(accounting.requested.to_double())
  accounting_json["complete"] = Json::number(accounting.complete.to_double())
  accounting_json["partial"] = Json::number(accounting.partial.to_double())
  accounting_json["failed"] = Json::number(accounting.failed.to_double())
  accounting_json["not_run"] = Json::number(accounting.not_run.to_double())
  accounting_json["violations"] = Json::array(
    accounting.violations().map(Json::string),
  )
  let diagnostics_json : Map[String, Json] = Map([])
  diagnostics_json["total"] = Json::number(diagnostics.length().to_double())
  diagnostics_json["by_kind"] = count_values(diagnostic_kinds)
  let discovery_json : Map[String, Json] = Map([])
  discovery_json["complete"] = Json::boolean(discovery_complete)
  discovery_json["diagnostics"] = Json::number(
    inputs.diagnostics().length().to_double(),
  )
  discovery_json["failures"] = discovery_failures_json(
    inputs.discovery_failures(),
  )
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.inventory-summary/1")
  m["module"] = Json::string(inventory.module_name())
  m["target"] = Json::string(inventory.target())
  m["scope"] = Json::object(scope_json)
  m["selected"] = Json::object(selected_json)
  m["excluded"] = Json::object(excluded_json)
  m["accounting"] = Json::object(accounting_json)
  m["diagnostics"] = Json::object(diagnostics_json)
  m["discovery"] = Json::object(discovery_json)
  m["complete_claim"] = Json::string(
    if discovery_complete {
      "all_files_known"
    } else {
      "discovery_incomplete"
    },
  )
  Json::object(m).stringify() + "\n"
}

///|
/// `rille scan`: the scoped structural scan document. Selector errors are
/// usage errors; a failed entry is recorded in the document, never raised.
/// With `--format summary` the dataset is still written, then described by one
/// bounded object.
fn run_scan(
  module_root : String,
  packages : Array[String],
  files : Array[String],
  entries : Array[String],
  declaration_ids : Array[String],
  depth : Int32,
  target : String,
  profile : @scan.Profile,
  findings : @scan.FindingScope,
  out : String?,
  format : String,
) -> String raise CliError {
  let repository = repository_from_disk(module_root, target)
  let snapshot = repository.inputs().id()
  // A declaration id is exact: a malformed one is a usage error, not a name
  // to guess at. A framed selector names the snapshot and target it was
  // printed for, and selects nothing in another one.
  let declarations : Array[@inventory.DeclarationId] = []
  let declaration_texts : Array[String] = []
  for text in declaration_ids {
    if @inventory.is_declaration_selector(text) {
      match @inventory.parse_declaration_selector(text) {
        Ok(selector) => {
          if selector.target() != target {
            raise Usage(
              "scan: --declaration-id: the selector is for target `\{selector.target()}`, this scan reads `\{target}`",
            )
          }
          if selector.source_snapshot() != snapshot {
            raise Usage(
              "scan: --declaration-id: the selector is for source snapshot \{selector.source_snapshot()}, this module is now \{snapshot}; print a fresh selector with `rille inventory` or `rille coverage`",
            )
          }
          declarations.push(selector.declaration())
        }
        Err(reason) => raise Usage("scan: --declaration-id: \{reason}")
      }
    } else {
      match @inventory.parse_canonical_declaration(text) {
        Ok(_) => declaration_texts.push(text)
        Err(reason) => raise Usage("scan: --declaration-id \{text}: \{reason}")
      }
    }
  }
  let selection = @inventory.Selection::new(
    packages~,
    files~,
    entries~,
    declarations~,
    declaration_texts~,
  )
  let result = @scan.scan(
    repository,
    selection,
    profile~,
    findings~,
    depth~,
    producer=producer(module_root),
  ) catch {
    e => raise Usage("\{e}")
  }
  match (profile, out) {
    (@scan.Profile::Evidence, _) => {
      let dataset = @dataset.Dataset::build(result)
      @evidence.enrich(dataset, result, repository)
      match out {
        Some(dir) => {
          write_dataset(dir, dataset)
          if format == "summary" {
            dataset.scan_summary(dir).stringify() + "\n"
          } else {
            dataset_summary(dir, dataset)
          }
        }
        None => dataset.document().stringify(indent=2) + "\n"
      }
    }
    (_, Some(dir)) => {
      let dataset = @dataset.Dataset::build(result)
      write_dataset(dir, dataset)
      if format == "summary" {
        dataset.scan_summary(dir).stringify() + "\n"
      } else {
        dataset_summary(dir, dataset)
      }
    }
    (_, None) => result.to_json().stringify(indent=2) + "\n"
  }
}

///|
/// The directories discovery could not list or classify: the count, the first
/// 20 with their code and message, and how many were left out.
fn discovery_failures_json(
  failures : Array[@inventory.DiscoveryFailure],
) -> Json {
  let items : Array[Json] = []
  for failure in failures {
    if items.length() >= 20 {
      break
    }
    items.push(
      Json::object(
        Map([
          ("path", Json::string(failure.path())),
          ("code", Json::string(failure.code())),
          ("message", Json::string(failure.message())),
        ]),
      ),
    )
  }
  Json::object(
    Map([
      ("count", Json::number(failures.length().to_double())),
      ("items", Json::array(items)),
      (
        "omitted",
        Json::number((failures.length() - items.length()).to_double()),
      ),
    ]),
  )
}
