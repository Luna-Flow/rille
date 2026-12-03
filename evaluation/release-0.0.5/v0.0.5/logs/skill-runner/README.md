# `rille_run` verification

`skill/scripts/rille-run.test.sh` run with bash and zsh against the release
builds (native `rille.exe`, wasm `rille.wasm` under `moonrun --policy`) of the
tree named in `ENVIRONMENT`:

```bash
bash skill/scripts/rille-run.test.sh /abs/rille.exe /abs/rille.wasm
zsh  skill/scripts/rille-run.test.sh /abs/rille.exe /abs/rille.wasm
```

| Shell | Checks | Status |
| --- | --- | --- |
| bash 3.2.57 | 27 passed, 0 failed (`bash.stdout`) | 0 |
| zsh 5.9 | 27 passed, 0 failed (`zsh.stdout`) | 0 |

The module, dataset, ledger and policy directories are created under a path
containing spaces and non-ASCII characters (`work dir/数据 é/...`). Checked:
the runner's refusals (no mode, no class, unknown class, relative paths,
missing policy file) return 125 without starting rille; native and wasm modes
run; each class's policy allows its operation; `query` cannot scan and
`readonly` cannot initialize a ledger (exit 3, nothing written); a ledger
note containing `$(...)`, backquotes, quotes, `;`, `*`, `&`, `|` and
non-ASCII text is stored literally and nothing is executed; `ledger` cannot
read the module and `ledger-module` can (`source_bounds_verified: true`);
validation leaves the ledger unchanged, and the query and ledger commands leave
the dataset unchanged (SHA-256 over every file).

Mutant controls (copies of the runner, deleted after the run), each rejected
by the same test:

| Mutant | Change | Failed checks |
| --- | --- | --- |
| word splitting | `"$@"` replaced by `$*` in both modes | 14 |
| `eval` | the wasm command built as a string and passed to `eval` | 14 |
