// `rille parse`: which files parse, and the rate.

///|
/// The parse report of files: one line per file with reports (the number
/// of reports and the first one), then the totals and the rate to one
/// decimal.
fn parse_report(results : Array[(String, Array[@syntax.Diagnostic])]) -> String {
  let buf = StringBuilder()
  let mut failed = 0
  for result in results {
    let (path, reports) = result
    if reports.length() > 0 {
      failed += 1
      let first = reports[0]
      buf.write_string(
        "FAIL \{path}: \{reports.length()} report(s); first at \{first.span.start_line}:\{first.span.start_col}: \{first.message}\n",
      )
    }
  }
  let total = results.length()
  let parsed = total - failed
  let rate = if total == 0 {
    "n/a"
  } else {
    let tenths = parsed * 1000 / total
    "\{tenths / 10}.\{tenths % 10}"
  }
  buf.write_string(
    "files \{total} parsed \{parsed} failed \{failed} (rate \{rate} %)",
  )
  buf.to_string()
}
