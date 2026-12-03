// The bounded scan summary: what a persisted scan is, without the graph,
// inventory or evidence payloads. It is a projection of the dataset the scan
// just wrote, so it can never describe bytes that were not stored.

///|
/// Diagnostic counts by exact code, in code order. The counts cover every
/// diagnostic record of the dataset; no message is truncated or rewritten.
pub fn Dataset::diagnostic_counts(self : Dataset) -> Json {
  let counts : Map[String, Int32] = Map([])
  for record in self.diagnostics {
    counts[record.kind] = counts.get(record.kind).unwrap_or(0) + 1
  }
  let codes : Array[String] = counts.keys().collect()
  codes.sort()
  let m : Map[String, Json] = Map([])
  for code in codes {
    m[code] = Json::number(counts.get(code).unwrap_or(0).to_double())
  }
  Json::object(m)
}

///|
/// Coverage accounting for every selected entry: the status buckets sum to the
/// selected count by construction, and each non-complete entry keeps its exact
/// reasons. The failure list is bounded; the counts are not.
pub fn Dataset::coverage_summary(self : Dataset) -> Json {
  let statuses : Map[String, Int32] = Map([])
  let reasons : Map[String, Int32] = Map([])
  let by_kind : Map[String, Map[String, Int32]] = Map([])
  let failures : Array[Json] = []
  let mut failures_omitted = 0
  for entry in self.entries {
    let status = entry.status.text()
    statuses[status] = statuses.get(status).unwrap_or(0) + 1
    let kind = entry.id.declaration().kind().name()
    let per_kind = match by_kind.get(kind) {
      Some(value) => value
      None => {
        let fresh : Map[String, Int32] = Map([])
        by_kind[kind] = fresh
        fresh
      }
    }
    per_kind[status] = per_kind.get(status).unwrap_or(0) + 1
    for reason in entry.reasons() {
      reasons[reason] = reasons.get(reason).unwrap_or(0) + 1
    }
    if status != "complete" {
      if failures.length() >= 20 {
        failures_omitted += 1
      } else {
        let item : Map[String, Json] = Map([])
        item["entry_id"] = Json::string(entry.id.serialized_id())
        item["declaration"] = Json::string(entry.id.declaration().canonical())
        item["file"] = Json::string(entry.file)
        item["status"] = Json::string(status)
        item["reasons"] = Json::array(
          entry.reasons().map(Json::string).collect(),
        )
        failures.push(Json::object(item))
      }
    }
  }
  let by_status : Map[String, Json] = Map([])
  let status_names : Array[String] = statuses.keys().collect()
  status_names.sort()
  for name in status_names {
    by_status[name] = Json::number(statuses.get(name).unwrap_or(0).to_double())
  }
  let reason_counts : Map[String, Json] = Map([])
  let reason_names : Array[String] = reasons.keys().collect()
  reason_names.sort()
  for name in reason_names {
    reason_counts[name] = Json::number(
      reasons.get(name).unwrap_or(0).to_double(),
    )
  }
  let kinds : Map[String, Json] = Map([])
  let kind_names : Array[String] = by_kind.keys().collect()
  kind_names.sort()
  for name in kind_names {
    let per_kind = by_kind.get(name).unwrap_or(Map([]))
    let counts : Map[String, Json] = Map([])
    let names : Array[String] = per_kind.keys().collect()
    names.sort()
    for status_name in names {
      counts[status_name] = Json::number(
        per_kind.get(status_name).unwrap_or(0).to_double(),
      )
    }
    kinds[name] = Json::object(counts)
  }
  let facts = self.statistics
  let buckets = facts.entries_complete +
    facts.entries_partial +
    facts.entries_failed +
    facts.entries_not_run
  let m : Map[String, Json] = Map([])
  m["selected"] = Json::number(facts.entries_total.to_double())
  m["complete"] = Json::number(facts.entries_complete.to_double())
  m["partial"] = Json::number(facts.entries_partial.to_double())
  m["failed"] = Json::number(facts.entries_failed.to_double())
  m["not_run"] = Json::number(facts.entries_not_run.to_double())
  m["bucket_sum"] = Json::number(buckets.to_double())
  m["invariant_ok"] = Json::boolean(buckets == facts.entries_total)
  m["by_status"] = Json::object(by_status)
  m["by_reason"] = Json::object(reason_counts)
  m["by_declaration_kind"] = Json::object(kinds)
  m["failures"] = Json::array(failures)
  m["failures_omitted"] = Json::number(failures_omitted.to_double())
  Json::object(m)
}

///|
/// `rille.scan-summary/1`: one compact object for a scan that just persisted
/// its dataset. It names the dataset, the snapshot it read, its configuration
/// and the scalar statistics, and nothing that would grow with the source.
pub fn Dataset::scan_summary(self : Dataset, out : String) -> Json {
  let m : Map[String, Json] = Map([])
  m["schema"] = Json::string("rille.scan-summary/1")
  m["out"] = Json::string(out)
  m["dataset"] = Json::string(self.dataset_id())
  m["source_snapshot"] = Json::string(self.snapshot.id())
  m["analysis_key"] = Json::string(self.analysis_key)
  m["producer"] = producer_json(self.producer)
  m["target"] = Json::string(self.snapshot.target)
  m["profile"] = Json::string(self.profile)
  m["finding_scope"] = Json::string(self.finding_scope)
  m["statistics"] = statistics_json(self.statistics)
  m["diagnostic_counts"] = self.diagnostic_counts()
  m["coverage"] = self.coverage_summary()
  m["manifest_path"] = Json::string("manifest.json")
  Json::object(m)
}
