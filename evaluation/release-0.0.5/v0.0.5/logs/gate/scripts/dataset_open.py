#!/usr/bin/env python3
"""Times one dataset-reading command natively and on wasm-gc, three warm runs
each, on datasets of wide modules (one function per package). Usage:
dataset_open.py <rille.wasm> <rille.exe> <dir holding db1030 and db4120>"""
import json, os, subprocess, sys, time

wasm, native, perf = sys.argv[1:]
moonrun = os.path.expanduser("~/.moon/bin/moonrun")
out = {"note": "one dataset-reading command (coverage --limit 1) on modules "
       "of 1030 and 4120 one-function packages; three warm runs; wasm-gc "
       "through moonrun", "runs": {}}
for db in ["db1030", "db4120"]:
    path = f"{perf}/{db}"
    row = {"manifest_bytes": os.path.getsize(path + "/manifest.json"),
           "entries_bytes": os.path.getsize(path + "/entries.jsonl")}
    for label, cmd in [("native", [native]), ("wasm-gc", [moonrun, wasm, "--"]),
                       ("wasm-gc version only", [moonrun, wasm, "--"])]:
        args = (["version"] if "version" in label
                else ["coverage", "--db", path, "--limit", "1"])
        seconds = []
        for _ in range(3):
            start = time.perf_counter()
            p = subprocess.run(cmd + args, capture_output=True)
            seconds.append(round(time.perf_counter() - start, 3))
            assert p.returncode == 0, p.stderr
        row[label] = seconds
    out["runs"][db] = row
json.dump(out, sys.stdout, indent=2)
print()
