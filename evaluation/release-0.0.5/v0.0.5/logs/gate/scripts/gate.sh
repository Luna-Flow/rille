#!/bin/sh
# Final run: every command's stdout, stderr and exit status, one file each.
# Usage: gate.sh <repo> <out-dir> <v0.0.4 binary>
set -u
REPO="$1"
OUT="$2"
OLD="$3"
SCR="$OUT/work"
rm -rf "$OUT"
mkdir -p "$OUT" "$SCR"
cd "$REPO" || exit 2
NEW="$REPO/_build/native/release/build/cmd/rille/rille.exe"

step() {
  name="$1"
  shift
  printf '$ %s\n' "$*" > "$OUT/$name.cmd"
  "$@" > "$OUT/$name.stdout" 2> "$OUT/$name.stderr"
  status=$?
  echo "$status" > "$OUT/$name.status"
  printf '%-38s exit %s\n' "$name" "$status" >> "$OUT/SUMMARY"
}

{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "base: $(git rev-parse HEAD) plus the uncommitted changes recorded with these logs"
  echo "host: $(uname -sm)"
  moon --version
} > "$OUT/environment.txt" 2>&1

step 00-fmt moon fmt
step 02-check-all moon check --target all
step 03-test-native moon test --target native
step 04-test-wasm-gc moon test --target wasm-gc
step 05-test-js moon test --target js
step 06-test-wasm moon test --target wasm
step 07-info moon info
step 08-info-diff git diff --stat -- '*.mbti'
step 09-build-release moon build --target native --release
step 10-version "$NEW" version
step 11-help "$NEW" help
step 12-harness moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx

step 20-scan-repo "$NEW" scan --module testdata/acceptance/repo --profile evidence --out "$SCR/repo" --format summary
step 21-scan-boolean "$NEW" scan --module testdata/acceptance/boolean --profile evidence --out "$SCR/boolean" --format summary
step 22-scan-motivating "$NEW" scan --module doc/examples/motivating --profile evidence --out "$SCR/motivating" --format summary
step 23-validate-repo "$NEW" validate --db "$SCR/repo"
step 24-validate-boolean "$NEW" validate --db "$SCR/boolean"
step 25-coverage-repo "$NEW" coverage --db "$SCR/repo" --limit 5
step 26-coverage-groups-package "$NEW" coverage --db "$SCR/repo" --group-by package --limit 20
step 27-coverage-groups-reason "$NEW" coverage --db "$SCR/repo" --group-by reason --limit 20
step 28-findings-with-evidence "$NEW" findings --db "$SCR/repo" --format compact --limit 3 --with-evidence

SEL=$("$NEW" inventory --module testdata/acceptance/repo --target native \
  | grep -o '"selector": *"rille.declaration/1:[^"]*"' | head -1 \
  | sed 's/^"selector": *"//; s/"$//')
echo "$SEL" > "$OUT/30-selector.txt"
step 30-neg-selector-other-target "$NEW" scan --module testdata/acceptance/repo --target js --declaration-id "$SEL" --out "$SCR/neg-selector"
CAND=$("$NEW" findings --db "$SCR/motivating" --format compact --limit 1 | grep -o '"id":"cand-[0-9a-f]*"' | head -1 | sed 's/"id":"//; s/"$//')
step 31-obligations-site-unspecified "$NEW" obligations --db "$SCR/motivating" --id "$CAND" --kind remove_unreachable_branch
step 32-neg-obligations-budget "$NEW" obligations --db "$SCR/motivating" --id "$CAND" --kind remove_repeated_condition --max-output-bytes 100
step 33-neg-findings-budget "$NEW" findings --db "$SCR/repo" --format compact --max-output-bytes 50
step 34-ledger-init "$NEW" ledger init --db "$SCR/repo" --out "$SCR/ledger"
step 35-neg-ledger-module-on-query "$NEW" ledger query --db "$SCR/repo" --ledger "$SCR/ledger" --module testdata/acceptance/repo
step 36-ledger-validate "$NEW" ledger validate --db "$SCR/repo" --ledger "$SCR/ledger"
step 37-ledger-validate-module "$NEW" ledger validate --db "$SCR/repo" --ledger "$SCR/ledger" --module testdata/acceptance/repo
step 38-neg-ledger-validate-wrong-module "$NEW" ledger validate --db "$SCR/repo" --ledger "$SCR/ledger" --module doc/examples/motivating

step 40-v004-version "$OLD" version
step 41-v004-scan "$OLD" scan --module testdata/acceptance/repo --profile evidence --out "$SCR/v004"
step 42-v004-validate-new "$NEW" validate --db "$SCR/v004"
step 43-v004-findings-new "$NEW" findings --db "$SCR/v004" --limit 5
step 44-v004-coverage-new "$NEW" coverage --db "$SCR/v004" --limit 5
step 45-v004-findings-evidence-new "$NEW" findings --db "$SCR/v004" --format compact --limit 3 --with-evidence

for pair in "semantics changed_state" "alpha same_name"; do
  set -- $pair
  pkg="$1"; entry="$2"
  for fmt in json text; do
    "$OLD" graph --module testdata/acceptance/repo --package "$pkg" --entry "$entry" --format "$fmt" > "$SCR/graph-old-$pkg-$fmt" 2>&1
    "$NEW" graph --module testdata/acceptance/repo --package "$pkg" --entry "$entry" --format "$fmt" > "$SCR/graph-new-$pkg-$fmt" 2>&1
    step "50-graph-$pkg-$fmt-diff" diff "$SCR/graph-old-$pkg-$fmt" "$SCR/graph-new-$pkg-$fmt"
  done
  "$OLD" audit --module testdata/acceptance/repo --package "$pkg" --entry "$entry" > "$SCR/audit-old-$pkg" 2>&1
  "$NEW" audit --module testdata/acceptance/repo --package "$pkg" --entry "$entry" > "$SCR/audit-new-$pkg" 2>&1
  step "51-audit-$pkg-diff" diff "$SCR/audit-old-$pkg" "$SCR/audit-new-$pkg"
done
rm -rf "$SCR"
