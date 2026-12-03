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
