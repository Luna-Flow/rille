"""Call resolutions that differ between two datasets of the same workload.

Usage: python3 -I call_transitions.py <before-db> <after-db>

Graph node ids are paths from the entry root, so a call present in both
graphs is matched by (entry, node id). Prints the count of each
(before -> after) transition among matched calls, the calls only one side
has (below a callee only one side expanded), and every changed back edge
and every resolved ambiguity with its callee.
"""
import collections
import json
import os
import sys


def calls(db):
    out = {}
    with open(os.path.join(db, "entries.jsonl")) as f:
        for line in f:
            e = json.loads(line)
            g = e.get("graph")
            if not g:
                continue
            with open(os.path.join(db, g)) as gf:
                graph = json.load(gf)
            for node in graph["nodes"]:
                r = node.get("resolution")
                if r is None:
                    continue
                state = r["status"]
                if state == "unresolved":
                    state += ":" + str(r.get("reason"))
                out[(e["entry"]["entry_id"], node["id"])] = (state, node.get("callee"), node.get("site"), e["entry"]["display"])
    return out


before, after = calls(sys.argv[1]), calls(sys.argv[2])
transitions = collections.Counter()
examples = collections.defaultdict(list)
for k in before.keys() & after.keys():
    a, b = before[k][0], after[k][0]
    if a != b:
        transitions[f"{a} -> {b}"] += 1
        examples[f"{a} -> {b}"].append({"entry": after[k][3], "callee": after[k][1], "site": after[k][2]})
only_before = collections.Counter(v[0] for k, v in before.items() if k not in after)
only_after = collections.Counter(v[0] for k, v in after.items() if k not in before)
print(json.dumps({
    "transitions": dict(sorted(transitions.items())),
    "calls_only_before": dict(sorted(only_before.items())),
    "calls_only_after": dict(sorted(only_after.items())),
    "examples": {k: sorted(v, key=lambda x: (x["entry"], x["site"] or "")) for k, v in sorted(examples.items())},
}, indent=2))
