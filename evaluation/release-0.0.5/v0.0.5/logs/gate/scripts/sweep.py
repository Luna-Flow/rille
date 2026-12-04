#!/usr/bin/env python3
"""Plans every rewrite kind for every candidate of the checked-in fixtures and
counts the outcomes. A violation is any plan that certifies a transformation,
states a correctness other than unknown, or fails for a reason other than the
rule not admitting the kind. Usage: sweep.py <rille binary> <scratch dir>"""
import json, subprocess, sys

binary, scratch = sys.argv[1], sys.argv[2]
fixtures = ["testdata/acceptance/repo", "testdata/acceptance/boolean",
            "doc/examples/motivating", "testdata/acceptance/models"]
kinds = ["remove_repeated_condition", "hoist_condition", "merge_branches",
         "extract_function", "fuse_loops", "cache_value",
         "remove_unreachable_branch"]
counts, violations = {}, []

def run(*args):
    p = subprocess.run([binary, *args], capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr

def bump(key):
    counts[key] = counts.get(key, 0) + 1

for index, fixture in enumerate(fixtures):
    db = f"{scratch}/sweep-{index}"
    status, _, err = run("scan", "--module", fixture, "--profile", "evidence",
                         "--out", db, "--format", "summary")
    if status != 0:
        violations.append({"fixture": fixture, "scan": err.strip()})
        continue
    _, out, _ = run("findings", "--db", db, "--format", "compact",
                    "--limit", "1000")
    for candidate in json.loads(out)["candidates"]:
        for kind in kinds:
            status, out, err = run("obligations", "--db", db, "--id",
                                   candidate["id"], "--kind", kind)
            case = {"fixture": fixture, "candidate": candidate["id"],
                    "kind": kind}
            if status != 0:
                if "does not apply to rule" in out + err:
                    bump("refused (rule does not admit kind)")
                else:
                    violations.append({**case, "error": (out + err).strip()})
                continue
            plan = json.loads(out)
            bump("plans")
            bump("status:" + plan.get("status", "?"))
            if ((plan.get("transformation_correctness") or {}).get("judgment")
                    != "unknown"
                    or plan.get("certifies_transformation") is not False):
                violations.append({**case, "plan": plan.get("status")})

json.dump({"fixtures": fixtures, "kinds": kinds, "counts": counts,
           "violations": violations}, sys.stdout, indent=2)
print()
