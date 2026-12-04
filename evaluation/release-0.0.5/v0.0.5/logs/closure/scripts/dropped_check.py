"""Every entry the Core recovery dropped is still excluded and still no entry.

Usage: python3 -I dropped_check.py <dropped-entries.json> <db>

Prints the count of dropped entries, how many still have their exclusion
diagnostic, how many are entries again, and the package's target-excluded
declarations that were not among the dropped ones. Exits 1 if any dropped
entry lost its diagnostic or became an entry.
"""
import json
import os
import sys

dropped = json.load(open(sys.argv[1]))
db = sys.argv[2]
diags = set()
for line in open(os.path.join(db, "diagnostics.jsonl")):
    d = json.loads(line)
    if d["kind"] == "target_excluded_declaration":
        diags.add(d["message"])
entries = set()
for line in open(os.path.join(db, "entries.jsonl")):
    d = json.loads(line)["entry"]["declaration"]
    name = (d["owner"] + "::" if d.get("owner") else "") + d["name"]
    entries.add(f"{d['package']}:{d['file']}:{d['start'][0]}:{d['start'][1]} {name}")
kept = [x for x in dropped if x["excluded_by"] in diags]
back = [x["declaration"] for x in dropped if x["declaration"].rsplit(" kind=", 1)[0] in entries]
others = sorted(
    m for m in diags
    if ":builtin/" in m and m not in {x["excluded_by"] for x in dropped}
)
print(json.dumps({
    "dropped": len(dropped),
    "still_excluded": len(kept),
    "entries_again": back,
    "other_builtin_exclusions": others,
}, indent=2))
sys.exit(0 if len(kept) == len(dropped) and not back else 1)
