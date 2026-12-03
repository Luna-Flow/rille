# Tests for rille-run.sh. Run it with each shell the procedures may use:
#
#   bash skill/scripts/rille-run.test.sh /abs/rille.exe /abs/rille.wasm
#   zsh  skill/scripts/rille-run.test.sh /abs/rille.exe /abs/rille.wasm
#
# It copies the procedure fixture module into a fresh directory whose path
# contains spaces and non-ASCII characters, writes the five policies for
# that directory, and checks: both modes run; each class's policy allows its
# operation; a denied operation exits 3 and writes nothing; arguments with
# shell metacharacters arrive literally; the runner's own refusals exit 125
# without starting rille. Prints one PASS or FAIL line per check and exits 1
# if any check fails.

set -u
if [ "$#" -ne 2 ]; then
  printf '%s\n' 'usage: rille-run.test.sh /abs/rille.exe /abs/rille.wasm' >&2
  exit 2
fi
EXE="$1"
WASM="$2"
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/rille-run.sh"

failures=0
pass() { printf 'PASS %s\n' "$1"; }
fail() {
  printf 'FAIL %s: %s\n' "$1" "$2"
  failures=$((failures + 1))
}
digest() { (cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do shasum -a 256 "$f"; done) | shasum -a 256; }

base="$(mktemp -d)"
W="$base/work dir/数据 é"
MOD="$W/module copy"
DB="$W/analysis db"
DB2="$W/denied db"
L="$W/ledger dir"
POL="$W/policies"
mkdir -p "$MOD" "$DB" "$DB2" "$L" "$POL"
cp "$here/../examples/procedures/moon.mod" "$MOD/"
cp -R "$here/../examples/procedures/src" "$MOD/src"

write_policy() { printf '%s\n' "$2" > "$POL/$1.json"; }
write_policy readonly "{ \"fs\": { \"read\": [ \"$MOD\" ] } }"
write_policy query "{ \"fs\": { \"read\": [ \"$DB\", \"$DB2\" ] } }"
write_policy artifact "{ \"fs\": { \"read\": [ \"$MOD\", \"$DB\" ], \"write\": [ \"$DB\" ] } }"
write_policy ledger "{ \"fs\": { \"read\": [ \"$DB\", \"$L\" ], \"write\": [ \"$L\" ] } }"
write_policy ledger-module "{ \"fs\": { \"read\": [ \"$MOD\", \"$DB\", \"$L\" ], \"write\": [ \"$L\" ] } }"

# check NAME EXPECTED_STATUS PATTERN -- command...: runs the command, keeps
# its output in $out, and checks the status and that the output contains
# PATTERN (empty: no output check).
check() {
  local name="$1" want="$2" pattern="$3"
  shift 4
  out="$("$@" 2>&1)"
  local got=$?
  if [ "$got" -ne "$want" ]; then
    fail "$name" "status $got, expected $want: $(printf '%s' "$out" | head -c 300)"
  elif [ -n "$pattern" ] && ! printf '%s' "$out" | grep -qF -- "$pattern"; then
    fail "$name" "output lacks $pattern: $(printf '%s' "$out" | head -c 300)"
  else
    pass "$name"
  fi
}

# Runner refusals: nothing is started.
unset RILLE_MODE RILLE_WASM RILLE_POLICY_DIR RILLE_EXE
check "no mode is refused" 125 "RILLE_MODE must be wasm or native" -- rille_run query help
RILLE_MODE=native RILLE_EXE="$EXE"
check "no class is refused" 125 "usage: rille_run" -- rille_run
check "an unknown class is refused" 125 "unknown operation class: write" -- rille_run write help
RILLE_EXE="relative/rille.exe"
check "a relative executable is refused" 125 "must be an absolute path" -- rille_run query help

# Native mode.
RILLE_EXE="$EXE"
check "native help" 0 "ledger" -- rille_run query help

# Wasm mode under each class's policy.
RILLE_MODE=wasm RILLE_WASM="$WASM" RILLE_POLICY_DIR="$POL"
check "wasm help" 0 "ledger" -- rille_run readonly help
RILLE_WASM="rille.wasm"
check "a relative wasm path is refused" 125 "must be an absolute path" -- rille_run query help
RILLE_WASM="$WASM"
RILLE_POLICY_DIR="$W/no policies"
check "a missing policy file is refused" 125 "no policy for class query" -- rille_run query help
RILLE_POLICY_DIR="$POL"

check "readonly inventory of a spaced, non-ASCII module path" 0 '"schema"' -- \
  rille_run readonly inventory --module "$MOD" --target native --format summary
check "artifact scan into a spaced, non-ASCII dataset path" 0 '"candidates_unknown"' -- \
  rille_run artifact scan --module "$MOD" --target native --profile evidence \
  --findings selected --out "$DB" --format summary
check "query validate" 0 '"ok":true' -- rille_run query validate --db "$DB"
before="$(digest "$DB")"

# Denials: exit 3, nothing written.
check "query cannot scan (no module read, no write)" 3 "" -- \
  rille_run query scan --module "$MOD" --target native --out "$DB2" --format summary
if [ -z "$(ls -A "$DB2")" ]; then pass "the denied scan wrote nothing"; else fail "the denied scan wrote nothing" "$(ls -A "$DB2")"; fi
check "readonly cannot initialize a ledger" 3 "" -- rille_run readonly ledger init --db "$DB" --out "$L"
if [ -z "$(ls -A "$L")" ]; then pass "the denied ledger init wrote nothing"; else fail "the denied ledger init wrote nothing" "$(ls -A "$L")"; fi

# Queries and ledger operations, with an argument full of metacharacters.
check "query findings" 0 '"schema"' -- rille_run query findings --db "$DB" --format compact --limit 2 --max-output-bytes 12000
id="$(printf '%s' "$out" | grep -o '"id":"cand-[0-9a-f]*"' | head -n 1 | sed 's/"id":"\(.*\)"/\1/')"
if [ -n "$id" ]; then pass "a candidate id was read"; else fail "a candidate id was read" "none in findings output"; fi
check "ledger init" 0 "" -- rille_run ledger ledger init --db "$DB" --out "$L"
note='$(touch "'"$W"'/pwned") `touch x` "quoted" ; * & | 数据'
check "ledger annotate with metacharacters" 0 "" -- \
  rille_run ledger ledger annotate --db "$DB" --ledger "$L" --id "$id" --state examined --note "$note"
if [ -e "$W/pwned" ] || [ -e "x" ]; then fail "the note was not executed" "a file was created"; else pass "the note was not executed"; fi
# The ledger stores the note as a JSON string: only its quotes are escaped.
escaped="$(printf '%s' "$note" | sed 's/"/\\"/g')"
if grep -rqF -- "\"note\": \"$escaped\"" "$L"; then pass "the note is stored literally"; else fail "the note is stored literally" "not found in the ledger"; fi
check "ledger validate" 0 '"ok":true' -- rille_run ledger ledger validate --db "$DB" --ledger "$L"
ledger_before="$(digest "$L")"
check "ledger cannot read the module" 3 "" -- rille_run ledger ledger validate --db "$DB" --ledger "$L" --module "$MOD"
check "ledger-module validates source bounds" 0 '"source_bounds_verified":true' -- \
  rille_run ledger-module ledger validate --db "$DB" --ledger "$L" --module "$MOD"
if [ "$(digest "$L")" = "$ledger_before" ]; then pass "validation left the ledger unchanged"; else fail "validation left the ledger unchanged" "digest changed"; fi
if [ "$(digest "$DB")" = "$before" ]; then pass "queries and the ledger left the dataset unchanged"; else fail "queries and the ledger left the dataset unchanged" "digest changed"; fi

# Native mode on the same paths.
RILLE_MODE=native
check "native query validate on the spaced path" 0 '"ok":true' -- rille_run query validate --db "$DB"

[ -n "${KEEP-}" ] || rm -rf "$base"
if [ "$failures" -ne 0 ]; then
  printf '%s check(s) failed\n' "$failures"
  exit 1
fi
printf '%s\n' "all checks passed"
