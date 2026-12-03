# `inventory`: API

`inventory` is pure. The executable builds a `Repository`; the inventory
derives everything else.

- `Repository::new(module_name~, source_dir~, target~, packages~)` and
  `Repository::workspace` — the pure module view.
- `RepositoryFile::new`, `RepositoryPackage::new` — discovered files and
  packages, including read errors and target conditions.
- `Inventory::build(Repository)` — target-aware selection, parsing,
  declarations, diagnostics and package coverage.
- `Inventory::files`, `packages`, `declarations`, `diagnostics`, `coverage`,
  `entries`, `accounting`, `to_json`.
- `Accounting::new(files, coverage)`, `Accounting::violations` — derived
  counters and the invariants.
- `DeclarationId` — structural declaration identity; `display_name` and
  `reference` are display only.
- `Selection::new(packages~, files~, entries~)` and `Inventory::select` —
  selector composition and explicit ambiguity errors (`SelectorError`).
- `normalize_source_path`, `normalize_package_path` — path validation.

See [design](../design/inventory.md).
