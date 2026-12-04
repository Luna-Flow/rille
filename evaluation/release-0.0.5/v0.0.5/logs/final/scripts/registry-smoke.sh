#!/bin/sh
# Smoke test of the published package under a policy. It can run only after
# Luna-Flow/rille@0.0.5 is in the registry; before that every step fails at
# package resolution. Usage:
#   registry-smoke.sh <repo> <scratch> [version]
# It copies the procedure fixture module, writes a readonly and an artifact
# policy for it, and checks through `moonx --experimental-policy` that: the
# published help lists the v0.0.5 commands; a readonly inventory runs; a
# scan into the allowed directory runs and validates; the same scan under
# the readonly policy is denied with exit 3 and writes nothing. One PASS or
# FAIL line per check; exit 1 if any fails.
set -u
REPO="$1"
SCR="$2"
VERSION="${3:-0.0.5}"
PKG="Luna-Flow/rille/cmd/rille@$VERSION"
rm -rf "$SCR/registry-smoke"
W="$SCR/registry-smoke"
MOD="$W/mod"
DB="$W/db"
DENIED="$W/denied"
mkdir -p "$W" "$DB" "$DENIED"
cp -R "$REPO/skill/examples/procedures" "$MOD"
rm -rf "$MOD/_build"
printf '{ "fs": { "read": [ "%s" ] } }\n' "$MOD" > "$W/readonly.json"
printf '{ "fs": { "read": [ "%s", "%s" ], "write": [ "%s" ] } }\n' "$MOD" "$DB" "$DB" > "$W/artifact.json"
printf '{ "fs": { "read": [ "%s" ] } }\n' "$DB" > "$W/query.json"

failures=0
check() {
  name="$1" want="$2" pattern="$3"
  shift 3
  out="$("$@" 2>&1)"
  got=$?
  if [ "$got" -ne "$want" ]; then
    printf 'FAIL %s: status %s, expected %s\n' "$name" "$got" "$want"
    failures=$((failures + 1))
  elif [ -n "$pattern" ] && ! printf '%s' "$out" | grep -qF -- "$pattern"; then
    printf 'FAIL %s: output lacks %s\n' "$name" "$pattern"
    failures=$((failures + 1))
  else
    printf 'PASS %s\n' "$name"
  fi
}

check "published version" 0 "rille $VERSION" moonx --experimental-policy "$W/readonly.json" "$PKG" version
for cmd in obligations coverage ledger; do
  check "help lists $cmd" 0 "rille $cmd" moonx --experimental-policy "$W/readonly.json" "$PKG" help
done
check "readonly inventory" 0 '"schema"' moonx --experimental-policy "$W/readonly.json" "$PKG" \
  inventory --module "$MOD" --target native --format summary
check "artifact scan" 0 '"candidates_unknown"' moonx --experimental-policy "$W/artifact.json" "$PKG" \
  scan --module "$MOD" --target native --profile evidence --out "$DB" --format summary
check "query validate" 0 '"ok":true' moonx --experimental-policy "$W/query.json" "$PKG" validate --db "$DB"
check "a scan under the readonly policy is denied" 3 "" moonx --experimental-policy "$W/readonly.json" "$PKG" \
  scan --module "$MOD" --target native --out "$DENIED" --format summary
if [ -z "$(ls -A "$DENIED")" ]; then
  printf 'PASS the denied scan wrote nothing\n'
else
  printf 'FAIL the denied scan wrote nothing\n'
  failures=$((failures + 1))
fi
[ "$failures" -eq 0 ] || exit 1
