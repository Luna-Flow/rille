# rille skill

An agent skill for [rille](../README.md) in the form of
[`moonbit-community/meta-skill`](https://github.com/moonbit-community/meta-skill):
`SKILL.md` (front matter `name` and `description`, when to use it, how to
run it, how to read its output), and `policy.example.json`, a sandbox
policy that allows reading one module and nothing else.

## What runs

The skill runs rille's own executable, `Luna-Flow/rille/cmd/rille`, built for
the linear-memory wasm backend, under `moonx --experimental-policy` (once a
version is published) or `moonrun --policy` from a checkout. The executable
reads files through `moonbitlang/x/fs`, which works under both.

## `meta-skill check`: what is not met, and why

The meta-skill form also asks for a module of its own whose single main
package does its I/O through `moonbit-community/miniio`, and which uses
neither `moonbitlang/x/fs` nor `moonbitlang/async`. This skill has no such
module yet: `miniio` 0.2.1, its latest version (2026-06-12), does not build
with `moonc v1.0.0-rc1+3c0520448` (2026-11-26, `moon 0.1.20261126`), which no
longer promotes trait methods to methods implicitly. The template that
`meta-skill` 0.1.1 generates fails the same way. The three errors:

| File of `miniio` 0.2.1 | Error |
| --- | --- |
| `fs.mbt:183:39` | `Type File has no method read_all` (needs `@miniio/io.Reader::read_all`) |
| `fs.mbt:219:16` | `Type File has no method write_reader` (needs `@miniio/io.Writer::write_reader`) |
| `types.mbt:244:28` | `Type Errno has no method to_string` (needs `Show::to_string`) |

`moonx moonbit-community/meta-skill@0.1.1 check skill` on this directory
reports 7 passed and 2 failed:

- failed: `missing moon.mod`, `missing moon.pkg` (the skill module above
  does not exist yet; with it, the checks "moon.mod depends on miniio",
  "moon.pkg imports miniio" and the wasm target checks apply too);
- passed: target is a directory, `SKILL.md` exists, front matter has `name`
  and `description`, does not use `moonbitlang/async`, does not use
  `moonbitlang/x/fs`, single main package (the last three trivially, as
  this directory has no code).

When a `miniio` that builds is released, a thin `skill` module follows: a
main package that reads the module through `miniio` and calls the same
command logic, so the skill runs under any WASIp1 host.
