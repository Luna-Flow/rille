#!/bin/sh
# Runs the commands the skill documents, on the procedure fixtures, and keeps
# every command, stdout, stderr and exit status. Usage:
#   sop.sh <repo> <scratch> <rille-0.0.4 native binary> [<core checkout> <core export>]
# The optional Core arguments are a git checkout holding moonbitlang/core
# commit 889712cf and a `git archive` export of that commit.
# The v0.0.5 commands run from this repository's release builds: the wasm
# build under `moonrun --policy`, the native build where no policy is needed.
set -u
REPO="$1"
SCR="$2"
OLD="$3"
CORE_GIT="${4:-}"
CORE="${5:-}"
OUT="$SCR/sop-out"
W="$REPO/_build/wasm/release/build/cmd/rille/rille.wasm"
N="$REPO/_build/native/release/build/cmd/rille/rille.exe"
MOD="$SCR/sop/mod"
DB="$SCR/sop/db"
L="$SCR/sop/ledger"
IN="$SCR/sop/input"
POL="$SCR/sop/policy"
rm -rf "$SCR/sop" "$OUT"
mkdir -p "$SCR/sop" "$IN" "$POL" "$OUT"
# moonrun resolves every policy root when it starts, so the dataset and ledger
# directories exist, empty, before the first command; scan --out and ledger
# init accept an empty directory.
mkdir -p "$DB" "$L"
cp -R "$REPO/skill/examples/procedures" "$MOD"
rm -rf "$MOD/_build"

step() {
  name="$1"
  shift
  printf '$ %s\n' "$*" > "$OUT/$name.cmd"
  "$@" > "$OUT/$name.stdout" 2> "$OUT/$name.stderr"
  echo $? > "$OUT/$name.status"
  printf '%-44s exit %s\n' "$name" "$(cat "$OUT/$name.status")" >> "$OUT/SUMMARY"
}
# A step run in a directory.
step_in() {
  dir="$1"
  shift
  name="$1"
  shift
  printf '$ (cd %s) %s\n' "$dir" "$*" > "$OUT/$name.cmd"
  (cd "$dir" && "$@") > "$OUT/$name.stdout" 2> "$OUT/$name.stderr"
  echo $? > "$OUT/$name.status"
  printf '%-44s exit %s\n' "$name" "$(cat "$OUT/$name.status")" >> "$OUT/SUMMARY"
}
json() { python3 -I -c "import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))" "$@"; }

# Policies, absolute paths.
echo "{ \"fs\": { \"read\": [\"$MOD\"] } }" > "$POL/readonly.json"
echo "{ \"fs\": { \"read\": [\"$MOD\", \"$DB\"], \"write\": [\"$DB\"] } }" > "$POL/artifact.json"
echo "{ \"fs\": { \"read\": [\"$DB\"] } }" > "$POL/query.json"
echo "{ \"fs\": { \"read\": [\"$DB\", \"$L\", \"$IN\"], \"write\": [\"$L\"] } }" > "$POL/ledger.json"
echo "{ \"fs\": { \"read\": [\"$DB\", \"$L\", \"$MOD\"] } }" > "$POL/ledger-module.json"
cp "$POL"/*.json "$OUT/"
RO="moonrun --policy $POL/readonly.json $W"
AR="moonrun --policy $POL/artifact.json $W"
Q="moonrun --policy $POL/query.json $W"
LG="moonrun --policy $POL/ledger.json $W"
LM="moonrun --policy $POL/ledger-module.json $W"

# 0. Identity: the tool, the toolchain, the revision.
step 00-version "$N" version
step 01-help "$N" help
step 02-moon-test-help moon test --help
step 03-moon-version moon version --all
step_in "$REPO" 04-revision git rev-parse HEAD
step_in "$REPO" 05-dirty git status --short
step 06-wasm-help-under-policy $RO help

# 1. The published 0.0.4, built from tag v0.0.4: legacy commands only.
DB4="$SCR/sop/db004"
step 10-v004-version "$OLD" version
step 11-v004-help "$OLD" help
step 12-v004-inventory "$OLD" inventory --module "$MOD"
step 13-v004-scan-out "$OLD" scan --module "$MOD" --profile evidence --out "$DB4"
step 14-v004-validate "$OLD" validate --db "$DB4"
step 15-v004-findings "$OLD" findings --db "$DB4" --limit 3
C4=$(json "$OUT/15-v004-findings.stdout" "d['candidates'][0]['id']")
step 16-v004-inspect-summary "$OLD" inspect --db "$DB4" --id "$C4" --view summary
step 17-v004-inspect-evidence "$OLD" inspect --db "$DB4" --id "$C4" --view evidence
step 18-v004-inspect-graph "$OLD" inspect --db "$DB4" --id "$C4" --view graph --max-nodes 20
step 19-v004-refuses-compact "$OLD" findings --db "$DB4" --format compact
step 19-v004-refuses-obligations "$OLD" obligations --db "$DB4" --id "$C4" --kind remove_repeated_condition
step 19-v004-refuses-inventory-summary "$OLD" inventory --module "$MOD" --format summary

# 2. The fixtures, on every target, and the oracle fixture.
for t in native wasm-gc js wasm; do
  step_in "$MOD" "20-fixtures-test-$t" moon test --target "$t"
done
step_in "$MOD" 24-fixtures-check-all moon check --target all
step_in "$MOD" 25-fixtures-fmt-check moon fmt --check
VER="$SCR/sop/verification"
cp -R "$REPO/skill/examples/verification" "$VER"
rm -rf "$VER/_build"
for t in native wasm-gc js wasm; do
  step_in "$VER" "26-verification-test-$t" moon test --target "$t"
done

# 3. P01 under policies.
step 30-inventory-summary $RO inventory --module "$MOD" --target native --format summary
step 31-scan-summary $AR scan --module "$MOD" --target native --profile evidence --findings selected --out "$DB" --format summary
step 32-validate $Q validate --db "$DB"
step 33-coverage $Q coverage --db "$DB" --limit 10 --max-output-bytes 12000
step 34-coverage-groups-package $Q coverage --db "$DB" --group-by package --limit 10 --max-output-bytes 12000
step 35-findings-groups $Q findings --db "$DB" --group-by rule --max-output-bytes 12000
step 36-findings-compact $Q findings --db "$DB" --format compact --limit 10 --max-output-bytes 12000
step 36-findings-compact-page2 $Q findings --db "$DB" --format compact --limit 10 --max-output-bytes 12000 --cursor "$(json "$OUT/36-findings-compact.stdout" "d['next_cursor']")"
step 37-findings-rcd-with-evidence $Q findings --db "$DB" --format compact --with-evidence --rule structural/repeated_condition_text --limit 10 --max-output-bytes 48000
pick() {
  json "$OUT/37-findings-rcd-with-evidence.stdout" "[c['id'] for c in d['candidates'] if '$1' in c['summary']][0]"
}
CI=$(pick twice_immutable)
CM=$(pick twice_mutable)
step 36-findings-all $Q findings --db "$DB" --format compact --limit 100 --max-output-bytes 60000
rule_pick() {
  json "$OUT/36-findings-all.stdout" "[c['id'] for c in d['candidates'] if c['rule'] == '$1' and '$2' in c['summary']][0]"
}
CD=$(rule_pick structural/deep_nesting count_guarded)
CB=$(json "$OUT/36-findings-all.stdout" "[c['id'] for c in d['candidates'] if c['rule'] == 'structural/similar_branch_shape' and 'p50::nested' in c['first_site']['site']][0]")
CL=$(rule_pick structural/similar_loop_shape "")
step 38-inspect-summary $Q inspect --db "$DB" --id "$CI" --view summary --max-output-bytes 12000
step 39-inspect-evidence $Q inspect --db "$DB" --id "$CI" --view evidence --max-output-bytes 48000
step 40-inspect-graph $Q inspect --db "$DB" --id "$CI" --view graph --max-nodes 40 --max-output-bytes 16000
step 41-inspect-batch $Q inspect --db "$DB" --id "$CI" --id "$CM" --view summary --max-output-bytes 24000
step 42-obl-rrc-immutable $Q obligations --db "$DB" --id "$CI" --kind remove_repeated_condition --max-output-bytes 48000
step 43-obl-rrc-mutable $Q obligations --db "$DB" --id "$CM" --kind remove_repeated_condition --max-output-bytes 48000
step 44-obl-rub-no-site $Q obligations --db "$DB" --id "$CI" --kind remove_unreachable_branch --max-output-bytes 48000
SITE=$(json "$OUT/44-obl-rub-no-site.stdout" "[o for o in d['obligations'] if o['proposition'] == 'path_unsatisfiable'][0]['subject_detail']['available_sites'][0]" 2>/dev/null || true)
if [ -z "$SITE" ]; then
  SITE=$(python3 -I -c "
import json,sys
d=json.load(open(sys.argv[1]))
def walk(x):
    if isinstance(x, dict):
        if 'available_sites' in x: return x['available_sites'][0]
        for v in x.values():
            r = walk(v)
            if r: return r
    if isinstance(x, list):
        for v in x:
            r = walk(v)
            if r: return r
print(walk(d) or '')" "$OUT/44-obl-rub-no-site.stdout")
fi
step 45-obl-rub-site $Q obligations --db "$DB" --id "$CI" --kind remove_unreachable_branch --site "$SITE" --max-output-bytes 48000
step 46-obl-rub-deep-nesting $Q obligations --db "$DB" --id "$CD" --kind remove_unreachable_branch --max-output-bytes 48000
step 47-obl-merge-branches $Q obligations --db "$DB" --id "$CB" --kind merge_branches --max-output-bytes 48000
step 48-obl-extract-function $Q obligations --db "$DB" --id "$CL" --kind extract_function --max-output-bytes 48000
step 49-obl-fuse-loops $Q obligations --db "$DB" --id "$CL" --kind fuse_loops --max-output-bytes 48000
step 50-obl-kind-not-admitted $Q obligations --db "$DB" --id "$CD" --kind hoist_condition
step 51-obl-unknown-kind $Q obligations --db "$DB" --id "$CI" --kind abstraction_design
# Every candidate with every kind: no plan may certify anything.
python3 -I - "$N" "$DB" > "$OUT/52-obl-sweep.stdout" 2> "$OUT/52-obl-sweep.stderr" <<'EOF'
import json, subprocess, sys
binary, db = sys.argv[1], sys.argv[2]
kinds = ["remove_repeated_condition", "hoist_condition", "merge_branches",
         "extract_function", "fuse_loops", "cache_value",
         "remove_unreachable_branch"]
out = subprocess.run([binary, "findings", "--db", db, "--format", "compact",
                      "--limit", "1000"], capture_output=True, text=True).stdout
counts, violations = {}, []
for c in json.loads(out)["candidates"]:
    for k in kinds:
        p = subprocess.run([binary, "obligations", "--db", db, "--id", c["id"],
                            "--kind", k], capture_output=True, text=True)
        key = c["rule"] + " " + k
        if p.returncode != 0:
            counts[key + " -> refused"] = counts.get(key + " -> refused", 0) + 1
            if "does not apply to rule" not in p.stdout + p.stderr:
                violations.append({"candidate": c["id"], "kind": k})
            continue
        plan = json.loads(p.stdout)
        counts[key + " -> " + plan["status"]] = counts.get(key + " -> " + plan["status"], 0) + 1
        if plan["transformation_correctness"]["judgment"] != "unknown" or plan["certifies_transformation"] is not False:
            violations.append({"candidate": c["id"], "kind": k, "status": plan["status"]})
json.dump({"counts": dict(sorted(counts.items())), "violations": violations}, sys.stdout, indent=2)
print()
EOF
echo $? > "$OUT/52-obl-sweep.status"
printf '%-44s exit %s\n' 52-obl-sweep "$(cat "$OUT/52-obl-sweep.status")" >> "$OUT/SUMMARY"

# 4. Budget refusals, and the smaller request that fits.
step 60-budget-findings $Q findings --db "$DB" --format compact --limit 10 --max-output-bytes 300
step 61-budget-findings-fits $Q findings --db "$DB" --format compact --limit 1 --max-output-bytes 3000
step 62-budget-inspect $Q inspect --db "$DB" --id "$CI" --view evidence --max-output-bytes 200
step 63-budget-coverage $Q coverage --db "$DB" --limit 10 --max-output-bytes 200
step 64-budget-obligations $Q obligations --db "$DB" --id "$CI" --kind remove_repeated_condition --max-output-bytes 200
step 65-usage-group-by-limit $Q findings --db "$DB" --group-by rule --limit 3
step 66-usage-evidence-needs-compact $Q findings --db "$DB" --with-evidence
step 67-usage-scan-summary-needs-out $RO scan --module "$MOD" --format summary
step 68-usage-inventory-package-needs-summary $RO inventory --module "$MOD" --package p10

# 5. Policy denials write nothing.
step 70-deny-scan-under-query $Q scan --module "$MOD" --profile evidence --out "$SCR/sop/db-denied" --format summary
test -e "$SCR/sop/db-denied"; echo "db-denied exists: $?" > "$OUT/70-deny-scan-under-query.after"
step 71-deny-ledger-under-query $Q ledger init --db "$DB" --out "$L"
test -e "$L/ledger.json"; echo "ledger.json exists: $?" > "$OUT/71-deny-ledger-under-query.after"
step 72-deny-findings-under-readonly $RO findings --db "$DB" --limit 1

# 6. A ledger session.
digest() {
  python3 -I -c "
import hashlib, os, sys
root = sys.argv[1]
h = hashlib.sha256()
for d, _, fs in sorted(os.walk(root)):
    for f in sorted(fs):
        p = os.path.join(d, f)
        h.update(os.path.relpath(p, root).encode()); h.update(open(p, 'rb').read())
print(h.hexdigest())" "$1"
}
digest "$DB" > "$OUT/80-dataset-digest-before"
step 81-ledger-init $LG ledger init --db "$DB" --out "$L"
step 82-annotate-investigating $LG ledger annotate --db "$DB" --ledger "$L" --id "$CM" --state investigating --note "does the second ready && enabled test see the value the first saw?"
EV_RD=$(json "$OUT/37-findings-rcd-with-evidence.stdout" "[p['id'] for c in d['candidates'] if c['id'] == '$CM' for p in c['evidence_summary']['propositions'] if p['proposition'] == 'same_reaching_definition'][0]")
EV_PE_M=$(json "$OUT/37-findings-rcd-with-evidence.stdout" "[p['id'] for c in d['candidates'] if c['id'] == '$CM' for p in c['evidence_summary']['propositions'] if p['proposition'] == 'predicate_equivalence'][0]")
EV_PE_I=$(json "$OUT/39-inspect-evidence.stdout" "[r['id'] for r in d['evidence'] if r['proposition'] == 'predicate_equivalence'][0]")
# The test log, as a ledger artifact.
mkdir -p "$L/artifacts"
cp "$OUT/20-fixtures-test-native.stdout" "$L/artifacts/p10-test-native.txt"
SHA=$(shasum -a 256 "$L/artifacts/p10-test-native.txt" | cut -d' ' -f1)
cat > "$IN/claim-mutable.json" <<EOF
{"claim_id":"claim-mutable-merge","candidate_ids":["$CM"],
 "root_cause_key":"p10.twice_mutable.ready",
 "kind":"correctness",
 "proposition":"merging the two ready && enabled tests of twice_mutable into one test preserves its result and trace",
 "locations":[{"file":"src/p10/p10.mbt","start":[36,3],"end":[44,4]}],
 "assumptions":["the merge is p10::merged: one test, both bodies in order"],
 "target_restrictions":[],"contract_refs":[],
 "would_change_my_mind":"a valuation of (ready0, enabled) on which twice_mutable and merged differ",
 "proposed_remedy":null}
EOF
cat > "$IN/ev-mutable-witness.json" <<EOF
{"claim_id":"claim-mutable-merge","evidence_id":"ev-mutable-witness",
 "method":"differential_test","relation":"contradicts",
 "statement":"on ready0 = true, enabled = true twice_mutable returns 1 with trace [a] and merged returns 3 with trace [a, b]",
 "artifact_refs":[{"path":"artifacts/p10-test-native.txt","sha256":"$SHA"}],
 "analyzer_evidence_ids":[],
 "source_refs":[{"file":"src/p10/p10.mbt","start":[39,5],"end":[39,18]}],
 "limitations":["one valuation; the claim is universal, so one witness refutes it"],
 "counterexample":{"input":{"ready0":true,"enabled":true},"expected":{"result":1,"trace":["a"]},"observed":{"result":3,"trace":["a","b"]},"target":"native","assumptions":["merged is the proposed merge"]}}
EOF
cat > "$IN/ev-mutable-rd.json" <<EOF
{"claim_id":"claim-mutable-merge","evidence_id":"ev-mutable-reaching-definition",
 "method":"analyzer_fact","relation":"inconclusive",
 "statement":"the analyzer refutes same_reaching_definition for the two tests: ready has another reaching definition at the second test",
 "artifact_refs":[],"analyzer_evidence_ids":["$EV_RD"],"source_refs":[],
 "limitations":["a different reaching definition is not a different runtime value; it does not by itself refute the merge"],
 "counterexample":null}
EOF
cat > "$IN/ev-mutable-pe-upgrade.json" <<EOF
{"claim_id":"claim-mutable-merge","evidence_id":"ev-mutable-predicate-upgrade",
 "method":"analyzer_fact","relation":"supports",
 "statement":"cites the mutable candidate's predicate_equivalence record as support",
 "artifact_refs":[],"analyzer_evidence_ids":["$EV_PE_M"],"source_refs":[],
 "limitations":[],"counterexample":null}
EOF
cat > "$IN/decide-mutable.json" <<EOF
{"claim_id":"claim-mutable-merge","judgment":"refuted","disposition":"no_change",
 "evidence_ids":["ev-mutable-witness","ev-mutable-reaching-definition"],
 "reason":"the first branch assigns ready = false, so on (true, true) the merge runs the second body and the original does not",
 "reviewer":"maintainer"}
EOF
cat > "$IN/claim-immutable.json" <<EOF
{"claim_id":"claim-immutable-merge","candidate_ids":["$CI"],
 "root_cause_key":"p10.twice_immutable",
 "kind":"correctness",
 "proposition":"merging the two ready && enabled tests of twice_immutable into one test preserves its result and trace on every valuation of (ready, enabled)",
 "locations":[{"file":"src/p10/p10.mbt","start":[15,3],"end":[22,4]}],
 "assumptions":["ready and enabled are immutable Bool parameters","the merge is p10::merged"],
 "target_restrictions":[],"contract_refs":[],
 "would_change_my_mind":"a valuation on which twice_immutable and merged differ in result or trace",
 "proposed_remedy":"replace the two tests by p10::merged"}
EOF
cat > "$IN/ev-immutable-pe.json" <<EOF
{"claim_id":"claim-immutable-merge","evidence_id":"ev-immutable-predicate",
 "method":"analyzer_fact","relation":"supports",
 "statement":"predicate_equivalence of the two conditions is proven in the finite Boolean model semantic-local/4 over both sites",
 "artifact_refs":[],"analyzer_evidence_ids":["$EV_PE_I"],"source_refs":[],
 "limitations":["equal predicates only: effects, order and path execution are settled by the exhaustive test, not by this record"],
 "counterexample":null}
EOF
cat > "$IN/ev-immutable-test.json" <<EOF
{"claim_id":"claim-immutable-merge","evidence_id":"ev-immutable-exhaustive",
 "method":"differential_test","relation":"supports",
 "statement":"on all four valuations twice_immutable and merged return the hand-written result and trace",
 "artifact_refs":[{"path":"artifacts/p10-test-native.txt","sha256":"$SHA"}],
 "analyzer_evidence_ids":[],"source_refs":[],
 "limitations":["native target in this record; the same test passed on wasm-gc, js and wasm in the fixture logs"],
 "counterexample":null}
EOF
cat > "$IN/decide-immutable.json" <<EOF
{"claim_id":"claim-immutable-merge","judgment":"proven","disposition":"actionable",
 "evidence_ids":["ev-immutable-predicate","ev-immutable-exhaustive"],
 "reason":"the predicates are equal in the finite model and the exhaustive table over the two parameters shows equal result and trace",
 "reviewer":"maintainer"}
EOF
cp "$IN"/*.json "$OUT/"
step 83-claim-mutable $LG ledger claim --db "$DB" --ledger "$L" --input "$IN/claim-mutable.json"
step 84-record-mutable-witness $LG ledger record --db "$DB" --ledger "$L" --input "$IN/ev-mutable-witness.json"
step 85-record-mutable-rd $LG ledger record --db "$DB" --ledger "$L" --input "$IN/ev-mutable-rd.json"
step 86-record-refused-upgrade $LG ledger record --db "$DB" --ledger "$L" --input "$IN/ev-mutable-pe-upgrade.json"
step 87-decide-mutable $LG ledger decide --db "$DB" --ledger "$L" --input "$IN/decide-mutable.json"
step 88-annotate-examined $LG ledger annotate --db "$DB" --ledger "$L" --id "$CM" --state examined --note "refuted by the (true, true) witness; see claim-mutable-merge"
step 89-claim-immutable $LG ledger claim --db "$DB" --ledger "$L" --input "$IN/claim-immutable.json"
step 90-record-immutable-pe $LG ledger record --db "$DB" --ledger "$L" --input "$IN/ev-immutable-pe.json"
step 91-record-immutable-test $LG ledger record --db "$DB" --ledger "$L" --input "$IN/ev-immutable-test.json"
step 92-decide-immutable $LG ledger decide --db "$DB" --ledger "$L" --input "$IN/decide-immutable.json"
step 93-annotate-immutable-examined $LG ledger annotate --db "$DB" --ledger "$L" --id "$CI" --state examined --note "merge proven on the finite domain; see claim-immutable-merge"
step 94-annotate-deferred $LG ledger annotate --db "$DB" --ledger "$L" --id "$CD" --state deferred --note "deep_nesting carries no evidence records; the bound argument is in P20 and needs no rewrite here"
step 95-query-unexamined $LG ledger query --db "$DB" --ledger "$L" --state unexamined --limit 10 --max-output-bytes 12000
step 96-query-claim $LG ledger query --db "$DB" --ledger "$L" --id claim-mutable-merge --max-output-bytes 12000
step 97-budget-ledger-query $LG ledger query --db "$DB" --ledger "$L" --limit 10 --max-output-bytes 100
step 98-ledger-validate $LG ledger validate --db "$DB" --ledger "$L"
step 99-ledger-validate-module $LM ledger validate --db "$DB" --ledger "$L" --module "$MOD"
digest "$DB" > "$OUT/80-dataset-digest-after"
step 99-revalidate-dataset $Q validate --db "$DB"

# 7. Baseline and mutant controls: each mutant applies one faulty alternative
# to a copy of the fixtures; the suite must reject it. The copies are deleted.
mutant() {
  name="$1" file="$2" old="$3" new="$4"
  M="$SCR/sop/mutant-$name"
  rm -rf "$M"
  cp -R "$MOD" "$M"
  rm -rf "$M/_build"
  python3 -I -c "
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p).read()
assert s.count(old) == 1, 'mutation site not unique'
open(p, 'w').write(s.replace(old, new))" "$M/$file" "$old" "$new" || return
  (cd "$M" && git diff --no-index "$MOD/$file" "$M/$file") > "$OUT/100-mutant-$name.diff"
  step_in "$M" "100-mutant-$name" moon test --target native
  rm -rf "$M"
}
step_in "$MOD" 100-baseline moon test --target native
mutant p10-no-reassign src/p10/p10.mbt "    ready = false" "    ready = ready0"
mutant p20-advance-one src/p20/p20.mbt "        count += 1
        from = end + k
      }
    }
  }
  count
}

///|
/// The proposed patch" "        count += 1
        from = end + 1
      }
    }
  }
  count
}

///|
/// The proposed patch"
mutant p30-reordered src/p30/p30.mbt "  let value = advance(s)
  store(s, key, value)
  true" "  store(s, key, s.counter)
  let _ = advance(s)
  true"
mutant p40-exclusive src/p40/p40.mbt "pub fn clamp(x : Int32, lo : Int32, hi : Int32) -> Int32 {
  if x < lo {
    lo
  } else if x > hi {
    hi" "pub fn clamp(x : Int32, lo : Int32, hi : Int32) -> Int32 {
  if x < lo {
    lo
  } else if x >= hi {
    hi - 1"
mutant p50-early-return src/p50/p50.mbt "  if !test_a(a, trace) {
    trace.push(\"Z\")
  } else if" "  if !test_a(a, trace) {
    trace.push(\"Z\")
    return
  } else if"
mutant p60-fused src/p60/p60.mbt "  for i in 0..<n {
    trace.push(\"A\\{i}\")
    out[i] = src[i] * 2
  }
  let res = Array::make(n, 0)
  for i in 0..<n {
    trace.push(\"B\\{i}\")
    res[i] = out[i] + (if i + 1 < n { out[i + 1] } else { 0 })
  }
  res
}

///|
/// The fused loop" "  let res = Array::make(n, 0)
  for i in 0..<n {
    trace.push(\"A\\{i}\")
    out[i] = src[i] * 2
    trace.push(\"B\\{i}\")
    res[i] = out[i] + (if i + 1 < n { out[i + 1] } else { 0 })
  }
  res
}

///|
/// The fused loop"
mutant p70-baseline src/p70/p70.mbt "  while i >= 0 {" "  while i > 0 {"

# 8. The Core reference workload, when an export of the pinned commit exists.
if [ -n "$CORE" ]; then
  step_in "$CORE_GIT" 110-core-tree git rev-parse 889712cf 889712cf^{tree}
  CDB="$SCR/sop/core-db"
  step 111-core-scan "$N" scan --module "$CORE" --package builtin --target native --profile evidence --out "$CDB" --format summary
  step 112-core-validate "$N" validate --db "$CDB"
  step 113-core-findings-groups "$N" findings --db "$CDB" --group-by rule --max-output-bytes 12000
  step 114-core-coverage-failed-reasons "$N" coverage --db "$CDB" --status failed --group-by reason --limit 20 --max-output-bytes 12000
else
  echo "110-core NOT_RUN: no export of moonbitlang/core 889712cf given" >> "$OUT/SUMMARY"
fi

# 9. The repository's own checks: formatting changes nothing, every target
# type-checks, and the manual catalogs compile.
step_in "$REPO" 120-repo-fmt moon fmt
step_in "$REPO" 121-repo-fmt-diff git diff --stat
step_in "$REPO" 122-repo-check-all moon check --target all
step_in "$REPO" 123-manual-catalog-check node ../Luna-Flow.github.io/tools/lunadoc/cli.mjs check --compile .

# Paths of this machine are replaced in every log.
# A policy denial lists every ancestor it tried, so ancestors of the scratch
# directory are replaced too, longest first.
anc="$SCR"
up="<scratch>"
set -- -e "s#$SCR#<scratch>#g" -e "s#$REPO#<repo>#g"
[ -n "$CORE_GIT" ] && set -- "$@" -e "s#$CORE_GIT#<core-checkout>#g"
while [ "$anc" != "/" ]; do
  anc=$(dirname "$anc")
  up="$up/.."
  [ "$anc" = "/" ] && break
  set -- "$@" -e "s#\"$anc\"#\"$up\"#g" -e "s# $anc\$# $up#"
done
for f in "$OUT"/*; do
  sed -i '' "$@" -e "s#$HOME#~#g" "$f"
done
