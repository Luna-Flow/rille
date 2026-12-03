#!/bin/sh
# The final engineering gate of v0.0.5, on a clean checkout of one commit.
# Usage:
#   final.sh <repo> <scratch> <rille-0.0.4 native binary> <core checkout> <core export>
# It reruns the earlier gate (../../gate/scripts/gate.sh: format, type check,
# tests on four targets, interfaces, release build, harness, scans, budgets,
# ledger, 0.0.4 datasets, legacy graph and audit output) and the procedure
# run (../../skill/scripts/sop.sh: skill fixtures on four targets, the seven
# fixture mutants, policies, the Core workload, the manual catalog check),
# then adds: the wasm release build, the harness compared with the committed
# measurements, the runner test in bash and zsh, the documentation facts and
# their mutations, and source mutants of exact declaration identity, each of
# which the test suite must reject. Every command's stdout, stderr and exit
# status are kept, one file each, with machine paths replaced.
set -u
REPO="$1"
SCR="$2"
OLD="$3"
CORE_GIT="$4"
CORE="$5"
HERE="$REPO/evaluation/release-0.0.5/v0.0.5/logs"
OUT="$HERE/final"
mkdir -p "$SCR"
rm -rf "$OUT/gate" "$OUT/skill" "$OUT/steps"
mkdir -p "$OUT/steps"
S="$OUT/steps"
cd "$REPO" || exit 2

step_in() {
  dir="$1" name="$2"
  shift 2
  printf '$ (cd %s) %s\n' "$dir" "$*" > "$S/$name.cmd"
  (cd "$dir" && "$@") > "$S/$name.stdout" 2> "$S/$name.stderr"
  status=$?
  echo "$status" > "$S/$name.status"
  printf '%-40s exit %s\n' "$name" "$status" >> "$S/SUMMARY"
}

{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit: $(git rev-parse HEAD)"
  echo "dirty: $(git status --porcelain | wc -l | tr -d ' ') path(s)"
  echo "host: $(uname -sm)"
  moon --version
  bash --version | head -n 1
  zsh --version
} > "$OUT/environment.txt" 2>&1

# 1. The earlier gate, unchanged.
sh "$HERE/gate/scripts/gate.sh" "$REPO" "$OUT/gate" "$OLD"

# 2. Release builds of both targets, and their digests.
step_in "$REPO" 01-build-release-native moon build --target native --release
step_in "$REPO" 02-build-release-wasm moon build --target wasm --release
EXE="$REPO/_build/native/release/build/cmd/rille/rille.exe"
WASM="$REPO/_build/wasm/release/build/cmd/rille/rille.wasm"
step_in "$REPO" 03-release-digests shasum -a 256 "$EXE" "$WASM"

# 3. The harness, compared with the committed measurements.
moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx > "$SCR/measurements.json" 2> /dev/null
step_in "$REPO" 10-harness-vs-committed diff evaluation/release-0.0.5/v0.0.5/measurements.json "$SCR/measurements.json"

# 4. The procedure run: fixtures on four targets, seven mutants, policies,
# Core.
sh "$HERE/skill/scripts/sop.sh" "$REPO" "$SCR" "$OLD" "$CORE_GIT" "$CORE"
mkdir -p "$OUT/skill"
cp -R "$SCR/sop-out/." "$OUT/skill/"

# 5. The runner in both shells, against both release builds.
step_in "$REPO" 20-runner-bash bash skill/scripts/rille-run.test.sh "$EXE" "$WASM"
step_in "$REPO" 21-runner-zsh zsh skill/scripts/rille-run.test.sh "$EXE" "$WASM"

# 6. Documentation facts and the checker's own mutations.
step_in "$REPO" 30-doc-facts moon run scripts/doccheck/check.mbtx
step_in "$REPO" 31-doc-fact-mutations moon run scripts/doccheck/check.mbtx -- --mutations scripts/doccheck/mutations.json

# 7. Source mutants of exact declaration identity: each restores one form of
# the old name-based behavior in a copy of the commit; the native suite must
# fail on every one.
SRC="$SCR/final-src"
rm -rf "$SRC"
mkdir -p "$SRC"
git archive HEAD | tar -x -C "$SRC"
cp -R "$REPO/.mooncakes" "$SRC/.mooncakes" 2> /dev/null
step_in "$SRC" 40-identity-baseline moon test --target native
mutant() {
  name="$1" file="$2" old="$3" new="$4"
  M="$SCR/final-mutant-$name"
  rm -rf "$M"
  cp -R "$SRC" "$M"
  rm -rf "$M/_build"
  python3 -I -c "
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p).read()
assert s.count(old) == 1, 'mutation site not unique'
open(p, 'w').write(s.replace(old, new))" "$M/$file" "$old" "$new" || return
  (cd "$M" && git diff --no-index "$SRC/$file" "$M/$file") > "$S/41-identity-$name.diff"
  step_in "$M" "41-identity-$name" moon test --target native
  rm -rf "$M"
}
# The root drawn by its display name instead of its exact identity.
mutant root-by-name src/scan/scan.mbt "      @walk.draw_exact(
        resolver,
        declaration.id().exact_definition(full_package~),
        depth~,
      )" "      @walk.draw_with(
        resolver,
        package_path=full_package,
        entry=declaration.id().display_name(),
        depth~,
      )"
# An exact identity listed twice resolved to its first definition.
mutant ambiguous-exact-first src/resolve/resolve.mbt "    Some([def]) => Ok(def)
    Some(defs) if defs.length() > 1 =>" "    Some([def, ..]) => Ok(def)
    Some(defs) if defs.length() > 1 =>"
# Every site owned by the root instead of its nearest enclosing function.
mutant owner-is-root src/scan/scan.mbt "    let own = if node.is_function() { node } else { owner }" "    let own = owner"
# A declaration whose #cfg excludes the target kept as an entry.
mutant target-gate-ignored src/inventory/inventory.mbt "  self.has_body && !(self.target is Excluded(_))" "  self.has_body"
rm -rf "$SRC"

# Paths of this machine are replaced in every log.
for f in "$OUT/environment.txt" "$S"/* $(find "$OUT/gate" -type f); do
  sed -i '' -e "s#$SCR#<scratch>#g" -e "s#$REPO#<repo>#g" \
    -e "s#$CORE_GIT#<core-checkout>#g" -e "s#$HOME#~#g" "$f"
done
