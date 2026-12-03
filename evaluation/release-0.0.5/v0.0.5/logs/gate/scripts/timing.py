#!/usr/bin/env python3
"""Three warm runs of each workload with the release native build on this
repository's own module. Usage: timing.py <rille binary> <scratch dir>"""
import json, shutil, subprocess, sys, time

binary, scratch = sys.argv[1], sys.argv[2]
db = f"{scratch}/timing-self"
workloads = {
    "scan-self-evidence": ["scan", "--module", ".", "--profile", "evidence",
                           "--out", db, "--format", "summary"],
    "findings-compact-evidence-limit-50": [
        "findings", "--db", db, "--format", "compact", "--with-evidence",
        "--limit", "50"],
    "findings-compact-evidence-limit-50-budget-20000": [
        "findings", "--db", db, "--format", "compact", "--with-evidence",
        "--limit", "50", "--max-output-bytes", "20000"],
    "coverage-limit-20": ["coverage", "--db", db, "--limit", "20"],
    "coverage-groups-package": ["coverage", "--db", db, "--group-by",
                                "package", "--limit", "20"],
    "validate": ["validate", "--db", db],
}
runs = {}
for name, args in workloads.items():
    runs[name] = []
    for _ in range(3):
        if args[0] == "scan":
            shutil.rmtree(db, ignore_errors=True)
        start = time.perf_counter()
        p = subprocess.run([binary, *args], capture_output=True)
        runs[name].append({"seconds": round(time.perf_counter() - start, 3),
                           "exit": p.returncode,
                           "stdout_bytes": len(p.stdout)})
json.dump({"note": "warm runs only (no page-cache flush); release native "
           "build; workload = this repository's own module", "runs": runs},
          sys.stdout, indent=2)
print()
