# Eager vs deferred full validation

P01 ran `validate` right after every scan. This measures what that costs
against validating once, just before the report, the dataset the report
cites. [`measure.py`](measure.py) runs both orders three times each,
alternating, with the release native build of the commit that adds this
directory:

```bash
python3 measure.py <rille.exe> <scratch> fixtures=<repo>/skill/examples/procedures:p10 core=<core889>:builtin
```

Workloads: the procedure fixture module, package `p10`; moonbitlang/core
`889712cf`, package `builtin` (the Core recovery workload). Target native.

- **A**: scan, then `coverage`, `findings --group-by rule`, one compact page,
  `inspect` summary and evidence of its first candidate; the report cites that
  dataset.
- **B**: the same on the package, then the full `inventory` to find the
  declaration of the first candidate, a scan of that declaration alone by its
  exact selector, and the same queries on it; the report cites only the second
  dataset.

On Core the `inspect` summary of the first candidate does not fit 12,000
bytes and is refused with exit 2, as P01 expects; it is counted as a command.

## Result

[`result.json`](result.json) holds every command, its status, stdout bytes
and time.

| Workload | Scenario | Mode | Commands | `validate` runs | Stdout bytes | Artifact bytes | Elapsed (s, 3 runs) | `validate` time (s) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| fixtures | A | eager | 7 | 1 | 41,560 | 88,820 | 0.023 0.023 0.024 | 0.003 |
| fixtures | A | deferred | 7 | 1 | 41,560 | 88,820 | 0.022 0.023 0.023 | 0.003 |
| fixtures | B | eager | 15 | 2 | 123,170 | 139,135 | 0.048 0.048 0.049 | 0.003 + 0.003 |
| fixtures | B | deferred | 14 | 1 | 123,022 | 139,135 | 0.044 0.044 0.048 | 0.003 |
| core | A | eager | 7 | 1 | 31,631 | 18,060,023 | 1.081 1.141 1.153 | 0.150 |
| core | A | deferred | 7 | 1 | 31,631 | 18,060,023 | 1.082 1.147 1.152 | 0.150 |
| core | B | eager | 15 | 2 | 7,916,459 | 19,609,971 | 2.027 2.117 2.132 | 0.152 + 0.014 |
| core | B | deferred | 14 | 1 | 7,916,315 | 19,609,971 | 1.877 1.969 1.985 | 0.014 |

The dataset the report cites is byte-identical in both modes in every case
(same dataset id, same SHA-256 over every file).

- With one dataset (A) deferral changes nothing: the same commands run, in
  another order.
- With an exploratory dataset that the report does not cite (B), deferral
  removes that dataset's full validation: one command, about 140–150 bytes of
  stdout, and on Core about 0.15 s of about 2.1 s (the 18 MB package dataset;
  the one-declaration dataset validates in 0.014 s). Most of B's stdout is the
  module-wide inventory, which both modes run.
- Artifact bytes do not change: `validate` writes nothing.

## Why the full validation cannot be dropped

On a fresh fixture dataset, one evidence file and one graph were each
corrupted by one appended byte:

- `inspect --view evidence` of the candidate whose evidence was corrupted is
  refused: exit 4, `corrupt artifact evidence/….jsonl`. Every query verifies
  each file it reads against the manifest's size and digest.
- `findings --group-by rule`, which reads no graph, succeeds (exit 0).
- `validate` reports both files (exit 4).

So a query never returns data from a file that fails its digest, and it is
safe to query a fresh dataset before validating it. A file no query happened
to read is checked only by `validate`, so a report or an acceptance that cites
the dataset still needs it.

## Limits

Native build only; the wasm build under `moonrun` was not timed. Three runs
per mode; the timings are a wall-clock comparison on one machine, not a
benchmark.
