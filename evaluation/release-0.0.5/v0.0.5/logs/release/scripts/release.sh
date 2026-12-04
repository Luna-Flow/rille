#!/bin/sh
# The release gate of v0.0.5, on the release-preparation commit with the
# version bumped. Usage:
#   release.sh <repo> <scratch> <rille-0.0.4 native binary> <core checkout> <core export> <before commit>
# It is ../../closure/scripts/closure.sh without the mutation runs (the
# documentation checker's mutations, the identity mutants and the seven
# fixture mutants ran at the correctness closure and run again in CI), plus:
# the 0.0.4 graph and audit comparison with the producer version normalized,
# `moon package --frozen` with an inspection of the archive, and the skill
# bundle size. <before commit> is the closure commit: Core is scanned by its
# build and by this one.
set -u
trap 'trap - INT TERM; kill 0' INT TERM
REPO="$1"
SCR="$2"
OLD="$3"
CORE_GIT="$4"
CORE="$5"
BEFORE="$6"
HERE="$REPO/evaluation/release-0.0.5/v0.0.5/logs"
OUT="$HERE/release"
mkdir -p "$SCR"
rm -rf "$OUT/gate" "$OUT/skill" "$OUT/steps" "$OUT/core"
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

# 1. The earlier gate, unchanged. Its graph and audit diffs against 0.0.4
# now differ by the producer version; step 52 compares them normalized.
sh "$HERE/gate/scripts/gate.sh" "$REPO" "$OUT/gate" "$OLD"

# 2. Release builds of both targets, and their digests.
step_in "$REPO" 01-build-release-native moon build --target native --release
step_in "$REPO" 02-build-release-wasm moon build --target wasm --release
EXE="$REPO/_build/native/release/build/cmd/rille/rille.exe"
WASM="$REPO/_build/wasm/release/build/cmd/rille/rille.wasm"
step_in "$REPO" 03-release-digests shasum -a 256 "$EXE" "$WASM"
step_in "$REPO" 04-version "$EXE" version
step_in "$REPO" 05-version-flag "$EXE" --version
step_in "$REPO" 06-version-wasm moonrun "$WASM" version

# 3. The harness, compared with the committed measurements.
moon run evaluation/release-0.0.5/v0.0.5/run_validation.mbtx > "$SCR/measurements.json" 2> /dev/null
step_in "$REPO" 10-harness-vs-committed diff evaluation/release-0.0.5/v0.0.5/measurements.json "$SCR/measurements.json"

# 4. The procedure run without its mutant section (lines from the mutant
# controls to the Core workload are dropped from a copy of the script).
awk '/^# 7\. Baseline and mutant controls/ {skip=1} /^# 8\. The Core reference workload/ {skip=0} !skip' \
  "$HERE/skill/scripts/sop.sh" > "$SCR/sop-nomutants.sh"
sh "$SCR/sop-nomutants.sh" "$REPO" "$SCR" "$OLD" "$CORE_GIT" "$CORE"
mkdir -p "$OUT/skill"
cp -R "$SCR/sop-out/." "$OUT/skill/"
echo "100-mutant-* NOT_RUN: fixture mutants ran at the correctness closure" >> "$OUT/skill/SUMMARY"

# 5. The runner in both shells, against both release builds.
step_in "$REPO" 20-runner-bash bash skill/scripts/rille-run.test.sh "$EXE" "$WASM"
step_in "$REPO" 21-runner-zsh zsh skill/scripts/rille-run.test.sh "$EXE" "$WASM"

# 6. Documentation facts. The checker's mutations: NOT_RUN here.
step_in "$REPO" 30-doc-facts moon run scripts/doccheck/check.mbtx
echo "31-doc-fact-mutations                    NOT_RUN (run by CI)" >> "$S/SUMMARY"

# 6b. Every rewrite kind for every fixture candidate; policies and symlinks.
step_in "$REPO" 50-plan-sweep python3 -I "$HERE/gate/scripts/sweep.py" "$EXE" "$SCR"
sh "$HERE/gate/scripts/policy.sh" "$REPO" "$SCR"
for f in "$SCR/pol-out/"*; do
  case "$f" in
    */SUMMARY) cat "$f" >> "$S/SUMMARY" ;;
    *) cp "$f" "$S/" ;;
  esac
done

# 6c. Graph and audit of 0.0.4 and of this release, with the producer
# version of each normalized to `<version>`: any remaining difference is a
# graph or audit change, not the version bump.
N="$SCR/release-norm"
rm -rf "$N"
mkdir -p "$N"
norm() {
  sed -e 's/rille 0\.0\.[45] (commit/rille <version> (commit/' \
      -e 's/"version": *"0\.0\.[45]"/"version":"<version>"/g' "$1"
}
for pair in "semantics changed_state" "alpha same_name"; do
  set -- $pair
  pkg="$1"; entry="$2"
  for fmt in json text; do
    "$OLD" graph --module testdata/acceptance/repo --package "$pkg" --entry "$entry" --format "$fmt" > "$N/old" 2>&1
    "$EXE" graph --module testdata/acceptance/repo --package "$pkg" --entry "$entry" --format "$fmt" > "$N/new" 2>&1
    norm "$N/old" > "$N/old.n"; norm "$N/new" > "$N/new.n"
    step_in "$REPO" "52-graph-$pkg-$fmt-diff-version-normalized" diff "$N/old.n" "$N/new.n"
    step_in "$REPO" "53-graph-$pkg-$fmt-version-lines" sh -c "diff '$N/old' '$N/new' | grep -c '^[<>]' || true"
  done
  "$OLD" audit --module testdata/acceptance/repo --package "$pkg" --entry "$entry" > "$N/old" 2>&1
  "$EXE" audit --module testdata/acceptance/repo --package "$pkg" --entry "$entry" > "$N/new" 2>&1
  norm "$N/old" > "$N/old.n"; norm "$N/new" > "$N/new.n"
  step_in "$REPO" "54-audit-$pkg-diff-version-normalized" diff "$N/old.n" "$N/new.n"
done
rm -rf "$N"

# 7. The package archive, and what it holds.
step_in "$REPO" 70-package-frozen moon package --frozen
step_in "$REPO" 71-package-list moon package --frozen --list
ZIP="$(find "$REPO/_build" -maxdepth 3 -name '*.zip' -newer "$S/70-package-frozen.cmd" | head -n 1)"
if [ -n "$ZIP" ]; then
  step_in "$REPO" 72-package-archive-entries sh -c "unzip -Z1 '$ZIP' | sort"
  step_in "$REPO" 73-package-forbidden-entries sh -c "unzip -Z1 '$ZIP' | grep -E '(^|/)(_build|\.mooncakes|\.git|target)/|credentials|\.env$|\.DS_Store' && exit 1 || exit 0"
  step_in "$REPO" 74-package-size sh -c "ls -l '$ZIP' | awk '{print \$5}'; unzip -Z1 '$ZIP' | wc -l"
else
  echo "72-package-archive-entries               NOT_RUN: no archive found" >> "$S/SUMMARY"
fi

# 8. The skill bundle, as the publish workflow measures it.
step_in "$REPO" 80-skill-bundle-size python3 -I -c "
import os
files = 0; size = 0
for root, dirs, names in os.walk('skill'):
    for n in names:
        p = os.path.join(root, n)
        if os.path.islink(p): raise SystemExit('symlink ' + p)
        files += 1; size += os.path.getsize(p)
print('files', files, 'bytes', size, 'limit 1048576')
assert size < 1048576"

# 9. Core: the closure commit's build and this build.
C="$OUT/core"
mkdir -p "$C"
PRE="$SCR/release-before"
rm -rf "$PRE"
mkdir -p "$PRE"
git archive "$BEFORE" | tar -x -C "$PRE"
cp -R "$REPO/.mooncakes" "$PRE/.mooncakes" 2> /dev/null
rsync -a "$REPO/_build/" "$PRE/_build/"
step_in "$PRE" 60-before-build moon build --target native --release
rm -rf "$SCR/core-before" "$SCR/core-after"
step_in "$REPO" 61-core-scan-before "$PRE/_build/native/release/build/cmd/rille/rille.exe" scan --module "$CORE" --package builtin --target native --profile evidence --out "$SCR/core-before" --format summary
step_in "$REPO" 62-core-scan-after "$EXE" scan --module "$CORE" --package builtin --target native --profile evidence --out "$SCR/core-after" --format summary
step_in "$REPO" 63-core-validate-after "$EXE" validate --db "$SCR/core-after"
step_in "$REPO" 64-core-compare python3 -I "$HERE/closure/scripts/core_compare.py" "$SCR/core-before" "$SCR/core-after" builtin
step_in "$REPO" 65-core-call-transitions python3 -I "$HERE/closure/scripts/call_transitions.py" "$SCR/core-before" "$SCR/core-after"
step_in "$REPO" 67-core-selected-declarations python3 -I "$HERE/closure/scripts/core_compare.py" "$SCR/core-before" "$SCR/core-after" builtin --selected
step_in "$REPO" 66-core-dropped-still-excluded python3 -I "$HERE/closure/scripts/dropped_check.py" "$HERE/core-recovery/dropped-entries.json" "$SCR/core-after"
cp "$S"/6[1-7]-*.stdout "$C/"
rm -rf "$PRE"

for f in "$OUT/environment.txt" "$S"/* $(find "$OUT/gate" "$OUT/skill" "$C" -type f); do
  sed -i '' -e "s#$CORE#<core-export>#g" -e "s#$SCR#<scratch>#g" -e "s#$REPO#<repo>#g" \
    -e "s#$CORE_GIT#<core-checkout>#g" -e "s#$HOME#~#g" "$f"
done
