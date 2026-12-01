# Changelog

All notable changes to this repository are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## Unreleased

### Added

- Module `Luna-Flow/rille`, created from `Luna-Flow/template`, in layers:
  `source` (`SourceFile`, `Span`), `graph` (the decision graph model: kinds
  with their texts, `FnKey`, `SiteId`, `NodeId`, `Graph` built only through
  `GraphBuilder`, the JSON form of schema `rille.graph/0`), and the
  executable `cmd/rille` with its private argument parser.
- `syntax`: the only package that imports `moonbitlang/parser` (0.4.9);
  `diagnostics` gives the parser's reports as `Diagnostic` values with
  spans. `rille parse <dir>...` reports the files that do not parse and the
  parse rate.
