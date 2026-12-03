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
/// `rille inventory`: one `rille.inventory/1` document with the producer.
fn run_inventory(
  module_root : String,
  target : String,
) -> String raise CliError {
  let repository = repository_from_disk(module_root, target)
  let inventory = @inventory.Inventory::build(repository)
  let document = match inventory.to_json() {
    Json::Object(m) => {
      m["producer"] = producer_json(producer(module_root))
      Json::object(m)
    }
    other => other
  }
  document.stringify(indent=2) + "\n"
}

///|
/// `rille scan`: the scoped structural scan document. Selector errors are
/// usage errors; a failed entry is recorded in the document, never raised.
fn run_scan(
  module_root : String,
  packages : Array[String],
  files : Array[String],
  entries : Array[String],
  depth : Int32,
  target : String,
  profile : @scan.Profile,
  findings : @scan.FindingScope,
  out : String?,
) -> String raise CliError {
  let repository = repository_from_disk(module_root, target)
  let selection = @inventory.Selection::new(packages~, files~, entries~)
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
          dataset_summary(dir, dataset)
        }
        None => dataset.document().stringify(indent=2) + "\n"
      }
    }
    (_, Some(dir)) => {
      let dataset = @dataset.Dataset::build(result)
      write_dataset(dir, dataset)
      dataset_summary(dir, dataset)
    }
    (_, None) => result.to_json().stringify(indent=2) + "\n"
  }
}
