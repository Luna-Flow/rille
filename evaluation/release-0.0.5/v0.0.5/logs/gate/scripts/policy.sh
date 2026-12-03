#!/bin/sh
# Sandbox policy and symlink checks: the linear-memory wasm build under
# `moonrun --policy`, and the native build without a policy. A copy of the
# acceptance module gets a package directory that is a symlink to a package
# outside it. Usage: policy.sh <repo> <scratch>
set -u
REPO="$1"
P="$2/pol"
OUT="$2/pol-out"
W="$REPO/_build/wasm/release/build/cmd/rille/rille.wasm"
N="$REPO/_build/native/release/build/cmd/rille/rille.exe"
rm -rf "$P" "$OUT"
mkdir -p "$P/outside/src/x" "$P/mod" "$P/other" "$OUT"
cp -R "$REPO/testdata/acceptance/repo" "$P/mod/repo"
printf 'pub fn secret(b : Bool) -> Int { if b { 1 } else { 0 } }\n' > "$P/outside/src/x/x.mbt"
: > "$P/outside/src/x/moon.pkg"
ln -s "$P/outside/src/x" "$P/mod/repo/src/linked"
echo "{ \"fs\": { \"read\": [\"$P/mod/repo\"] } }" > "$P/ro.json"
echo "{ \"fs\": { \"read\": [\"$P/other\"] } }" > "$P/deny.json"
cp "$P/ro.json" "$OUT/73-policy-readonly.json"
cp "$P/deny.json" "$OUT/73-policy-other.json"
step() {
  name="$1"
  shift
  printf '$ %s\n' "$*" > "$OUT/$name.cmd"
  "$@" > "$OUT/$name.stdout" 2> "$OUT/$name.stderr"
  echo $? > "$OUT/$name.status"
  printf '%-38s exit %s\n' "$name" "$(cat "$OUT/$name.status")" >> "$OUT/SUMMARY"
}
step 73-policy-allowed moonrun --policy "$P/ro.json" "$W" graph --module "$P/mod/repo" --package semantics --entry changed_state --format text
step 73-policy-denied moonrun --policy "$P/deny.json" "$W" graph --module "$P/mod/repo" --package semantics --entry changed_state --format text
step 73-policy-scan-write-denied moonrun --policy "$P/ro.json" "$W" scan --module "$P/mod/repo" --profile structural --out "$P/mod/out" --format summary
step 74-symlink-policy-inventory moonrun --policy "$P/ro.json" "$W" inventory --module "$P/mod/repo" --format summary
step 74-symlink-policy-graph moonrun --policy "$P/ro.json" "$W" graph --module "$P/mod/repo" --package linked --entry secret --format text
step 74-symlink-native-graph "$N" graph --module "$P/mod/repo" --package linked --entry secret --format text
