# cmd/rille design

## Design goal

Keep every effect at the edge. The executable turns arguments into a
command, reads the files the command needs, calls the pure layers and
prints their result; nothing below it reads a file or prints.

## Design decisions

### Arguments are parsed without IO

`parse_args` is a private, pure function from the argument list to a command
or a message, tested in `args_wbtest.mbt`. The command type and the usage
text are private too: they are not part of any library interface.

### One status per kind of failure

An agent that calls rille reads the exit status before the text. `run` is
the whole command as a function from the arguments to the text to print or a
`CliError`; each kind of `CliError` has one status (usage 2, unreadable 3,
invalid configuration or sources 4, entry 5, defect 1), and `main` only
prints and exits. The tests in `run_wbtest.mbt` run `run` against fixture
modules in `testdata/cli` on every target; the statuses of the real process
were checked on native, js (Node.js) and wasm under `moonrun --policy`.

### Every output names its producer

A graph becomes the input of later analysis, so it must say what produced
it and from which source. `--version` prints the version and the commit,
and every output of `graph` carries a `Producer`: the `producer` object of
the JSON document, a comment line at the top of the other formats.

- The version is a constant of the source, `rille_version`; a test reads
  `moon.mod` and fails when the two differ, so it cannot go stale silently.
- The commit cannot be in the source of that commit. `build_commit.mbt`
  holds `None` in the repository, and the output says `commit unknown: not
  embedded: built from a source checkout`. The publish workflow runs
  `scripts/stamp-build-commit.sh` right after checkout (its prepare step),
  before build, check, tests and `moon publish`: the
  script refuses a working tree with changes and writes the checkout's
  commit into the file, so a published version names the commit it was
  published from. A test checks that a stamped commit is the checkout's
  `HEAD`, so a stamped file committed by mistake fails at the next commit.
  moon has no build-time hook that a registry build would also run.
- The module's commit is read from git's files at the module root or the
  nearest directory above it that has a `.git` (`.git` directory or
  `gitdir:` file of a worktree, `HEAD`, loose refs, `commondir`,
  `packed-refs`); git is not run. The search stops at the first `.git`
  whose reading is denied: under a sandbox policy that allows only the
  module, that is the checkout's own `.git`, the output says it is denied,
  and the sandbox reports one blocked read instead of one per directory up
  to `/`. The commit is
  `HEAD`'s: changes in the working tree are not seen.
- The graph records the target its files were chosen for, since the same
  entry can have different graphs on different targets.

## Boundaries

`inventory`, `scan`, `findings` and `inspect` keep the same boundary. The
inventory and scan build a pure `Repository`/`Workspace`; only the
executable reads the module. `scan --out DIR` is the only path that writes
analysis artifacts, and it requires both the explicit output path and a
WASM policy that allows writing `DIR`. Every other command is stdout-only.


The executable reads files through `moonbitlang/x/fs`, which has an
implementation for every backend: it builds and runs on native, wasm,
wasm-gc and js, and its tests run on each. On the linear-memory wasm backend
it runs under `moonrun --policy` (and, once published, `moonx
--experimental-policy`), which denies every host access the policy does not
name; rille needs read access to the module and nothing else. Node.js passes
its own path and the script's before the arguments, so the js build drops
two leading arguments and the others one (`program_args_js.mbt`,
`program_args.mbt`).
