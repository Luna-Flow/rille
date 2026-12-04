"""Compare two rille datasets of the same Core workload.

Usage: python3 -I core_compare.py <before-db> <after-db> <package> [--selected]

Prints one JSON object with, for each dataset: entry completion by stage,
call resolutions by status and unresolved reason, expanded function nodes,
back edges and depth limits, candidates by rule, distinct exact sites,
evidence judgments by proposition, and the package's target-excluded
declarations with whether any of them is an entry or an expanded callee.
Then the differences, and the candidates present in only one dataset keyed
by rule and exact sites. With --selected it prints instead the complete
selected declaration set of each dataset and whether they are equal.
"""
import collections
import json
import os
import re
import sys


def lines(path):
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line:
                yield json.loads(line)


def site_key(site):
    return (site.get("site"), site.get("declaration"))


def measure(db, package):
    out = {}
    entries = list(lines(os.path.join(db, "entries.jsonl")))
    status = collections.Counter(e["status"] for e in entries)
    stages = collections.Counter()
    for e in entries:
        for stage, s in (e.get("stages") or {}).items():
            stages[f"{stage}:{s['status']}"] += 1
    out["entries"] = dict(sorted(status.items()))
    out["stages"] = dict(sorted(stages.items()))
    out["entry_declarations"] = sorted(
        "{}:{}:{}:{} {}".format(
            d["package"], d["file"], d["start"][0], d["start"][1],
            (d["owner"] + "::" if d.get("owner") else "") + d["name"],
        )
        for d in (e["entry"]["declaration"] for e in entries)
    )
    calls = collections.Counter()
    reasons = collections.Counter()
    fn_spans = set()
    fn_nodes = 0
    for e in entries:
        g = e.get("graph")
        if not g:
            continue
        with open(os.path.join(db, g)) as f:
            graph = json.load(f)
        root = graph["root"]
        for node in graph["nodes"]:
            if node["kind"] == "fn" and node["id"] != root:
                fn_nodes += 1
                span = node["span"]
                fn_spans.add((span["file"], span["start"][0], span["start"][1]))
            r = node.get("resolution")
            if r is None:
                continue
            calls[r["status"]] += 1
            if r["status"] == "unresolved":
                reasons[r.get("reason")] += 1
    out["calls"] = dict(sorted(calls.items()))
    out["unresolved_by_reason"] = dict(sorted(reasons.items()))
    out["expanded_function_nodes"] = fn_nodes
    out["expanded_distinct_declarations"] = len(fn_spans)
    cands = list(lines(os.path.join(db, "candidates.jsonl")))
    out["candidates"] = len(cands)
    out["candidates_by_rule"] = dict(sorted(collections.Counter(c["rule"] for c in cands).items()))
    sites = set()
    for c in cands:
        for s in c["sites"]:
            sites.add(site_key(s))
    out["distinct_exact_sites"] = len(sites)
    out["distinct_bare_sites"] = len({s for s, _ in sites})
    out["sites_without_declaration"] = sum(1 for _, d in sites if not d)
    judgments = collections.Counter()
    for name in os.listdir(os.path.join(db, "evidence")):
        for ev in lines(os.path.join(db, "evidence", name)):
            judgments[f"{ev['proposition']}:{ev['judgment']['judgment']}"] += 1
    out["evidence"] = dict(sorted(judgments.items()))
    excluded = set()
    pattern = re.compile(r"declaration (\S+ \S+) is not built")
    for d in lines(os.path.join(db, "diagnostics.jsonl")):
        if d["kind"] == "target_excluded_declaration" and d.get("package") == package:
            m = pattern.search(d["message"])
            excluded.add(m.group(1) if m else d["message"])
    out["target_excluded"] = len(excluded)
    out["target_excluded_entries"] = sorted(excluded & set(out["entry_declarations"]))
    excluded_spans = set()
    for x in excluded:
        loc = x.split(" ")[0].split(":")
        excluded_spans.add((loc[1], int(loc[2]), int(loc[3])))
    out["target_excluded_expanded"] = sorted(
        "{}:{}:{}".format(*s) for s in fn_spans & excluded_spans
    )
    out["_cands"] = {
        (c["rule"], tuple(sorted(site_key(s) for s in c["sites"]))): c["id"] for c in cands
    }
    return out


def main():
    before, after, package = sys.argv[1], sys.argv[2], sys.argv[3]
    a, b = measure(before, package), measure(after, package)
    ca, cb = a.pop("_cands"), b.pop("_cands")
    diff = {}
    for k in a:
        if k == "entry_declarations":
            continue
        if a[k] != b[k]:
            diff[k] = {"before": a[k], "after": b[k]}
    same_selection = a["entry_declarations"] == b["entry_declarations"]
    ea, eb = a.pop("entry_declarations"), b.pop("entry_declarations")
    if len(sys.argv) > 4 and sys.argv[4] == "--selected":
        print(json.dumps({"equal": ea == eb, "count": len(eb), "before": ea, "after": eb}, indent=1))
        return
    only = lambda x, y: [
        {"rule": k[0], "sites": [list(s) for s in k[1]]} for k in sorted(set(x) - set(y))
    ]
    print(json.dumps({
        "before": a,
        "after": b,
        "same_entry_selection": same_selection,
        "entries_only_before": sorted(set(ea) - set(eb)),
        "entries_only_after": sorted(set(eb) - set(ea)),
        "differences": diff,
        "candidates_only_before": only(ca, cb),
        "candidates_only_after": only(cb, ca),
    }, indent=2, sort_keys=True))


main()
