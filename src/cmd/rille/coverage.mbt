// `rille coverage`: the per-entry coverage traces of a stored dataset, paged
// by status. Only the manifest and the entry records are read.

///|
fn run_coverage(
  db : String,
  status : String?,
  limit : Int32,
  cursor : String?,
  max_output_bytes : Int32?,
) -> String raise CliError {
  let view = read_metadata(db)
  let page = view.coverage_page(status~, limit~, cursor~, max_output_bytes~) catch {
    @dataset.DatasetError::StaleCursor(message~) =>
      raise Usage("coverage: " + message)
    @dataset.DatasetError::InvalidCursor(message~) =>
      raise Usage("coverage: " + message)
    @dataset.DatasetError::BudgetTooSmall(message~, ..) =>
      raise Usage("coverage: " + message)
    e => raise Invalid("coverage: \{e}")
  }
  page.stringify() + "\n"
}
