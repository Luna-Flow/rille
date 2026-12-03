# Inventory and selection: design

## Purpose

The inventory answers "what exists in this module for this target?" without
pretending that a successful graph construction means complete semantic
coverage. It is pure: the executable reads the module and hands the
inventory a `Repository`; tests and cached snapshots can build the same
value without touching the file system.

## Paths and identities

- A **package identity** is module-relative to the declared source directory
  (`""` is the source-root package). `--package` accepts this identity.
- A **source path** is module-root-relative (`src/interval/mul.mbt`).
  `--file` accepts this path.
- Paths are normalized: `.` parts are removed, `/`-absolute, drive-qualified
  and backslash paths are rejected, and `..` that leaves the module root is
  rejected.
- A declaration identity is the tuple `(package, file, kind, owner, name,
  start line, start column)`. Display text (`f`, `T::m`) is derived and is
  never compared to decide identity. Two declarations with the same display
  name in different packages or files are different identities.

## File dispositions

Every discovered `.mbt` file has exactly one disposition:

- selected (code file, target condition holds or is unknown);
- excluded as `test_file` (test files are not enumerated in v0.0.4);
- excluded as `target:<target>` (the file's target condition does not hold);
- excluded as `package_config_missing` (the package has no readable
  `moon.pkg`).

Therefore `discovered = selected + excluded` holds by construction. A
directory with `.mbt` files but no `moon.pkg` is a failed package rather than
a silent omission.

## Coverage and accounting

Coverage is a typed record per scope (`package` in the inventory, `entry` in a
scan). Each record has a status: `complete`, `partial`, `failed`, `not_run`.
The accounting object is computed from those records:

```text
requested = complete + partial + failed + not_run
```

Parser diagnostics, unreadable files, unknown target conditions and missing
package configuration are retained as diagnostics. A broken package is
`failed`; a package with a parser report or an unreadable selected file is
`partial`.

## Selection

- Package and file selectors contribute selected scopes by union.
- Entry selectors refine the selected scope.
- No selector means every eligible entry in every selected package.
- An entry that matches two or more declarations is an error listing the
  candidates. A bare name matches free functions; `Type::name` matches a
  method.
- Selection scope and resolution scope are independent. A file-level scan
  still resolves definitions from other files of the package and other
  packages in the module, and a resolver is created once per immutable
  workspace and target.

`--findings selected` filters reported findings by occurrence file;
`--findings reachable` does not. Neither changes what is resolved or drawn.
