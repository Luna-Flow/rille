#!/bin/sh
# The correctness closure gate of v0.0.5, on a clean checkout of one commit.
# Usage:
#   closure.sh <repo> <scratch> <rille-0.0.4 native binary> <core checkout> <core export> <before commit>
# It is ../../final/scripts/final.sh with its output in ../closure, three
# more source mutants (a target-excluded definition kept in the resolver
# index, recursion detected by display name, sites keyed by bare site id,
# unknown-owner sites collapsed to one), the plan sweep and the policy and
# symlink checks (../../gate/scripts/sweep.py and policy.sh),
# and the Core workload scanned by the build of <before commit> and by this
# build, compared by scripts/core_compare.py and scripts/call_transitions.py.
set -u
# Stopping the gate stops every command it started: a `moon` left running
# keeps the build lock of its directory and stalls the next run.
trap 'trap - INT TERM; kill 0' INT TERM
REPO="$1"
SCR="$2"
OLD="$3"
CORE_GIT="$4"
CORE="$5"
HERE="$REPO/evaluation/release-0.0.5/v0.0.5/logs"
OUT="$HERE/closure"
BEFORE="$6"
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

# 6b. Every rewrite kind planned for every fixture candidate; sandbox
# policies and symlinks.
step_in "$REPO" 50-plan-sweep python3 -I "$HERE/gate/scripts/sweep.py" "$EXE" "$SCR"
sh "$HERE/gate/scripts/policy.sh" "$REPO" "$SCR"
# Its own SUMMARY is appended to this one, never copied over it.
for f in "$SCR/pol-out/"*; do
  case "$f" in
    */SUMMARY) cat "$f" >> "$S/SUMMARY" ;;
    *) cp "$f" "$S/" ;;
  esac
done

# 7. Source mutants of exact declaration identity: each restores one form of
# the old name-based behavior in a copy of the commit; the native suite must
# fail on every one. The baseline builds the copy once; each mutant starts
# from that build (copied with its modification times), so only the changed
# package and its dependents are rebuilt.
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
  rsync -a "$SRC/" "$M/"
  python3 -I -c "
import sys
p, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p).read()
assert s.count(old) == 1, 'mutation site not unique'
open(p, 'w').write(s.replace(old, new))" "$M/$file" "$old" "$new" || {
    # A mutation whose text no longer occurs is a failure of the gate, never
    # a silent skip.
    echo "mutation site not found" > "$S/41-identity-$name.stderr"
    echo 255 > "$S/41-identity-$name.status"
    printf '%-40s exit %s\n' "41-identity-$name" 255 >> "$S/SUMMARY"
    rm -rf "$M"
    return
  }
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
# A definition whose #cfg excludes the target kept in the resolver index.
mutant resolver-gate-ignored src/resolve/resolve.mbt "            Some(false) => continue" "            Some(false) => file_target"
# Recursion detected by display name instead of exact declaration identity.
mutant recursion-by-name src/walk/walk.mbt "      if frame.stack.iter().any(k => k == def.exact()) {" "      if frame.stack.iter().any(k => k.display_name() == def.exact().display_name()) {"
# A finding's sites keyed by bare site id: the first owner wins.
mutant site-first-owner src/scan/scan.mbt "    if !anchors.contains(anchor) {
      anchors.push(anchor)" "    if !anchors.iter().any(a => a.site() == anchor.site()) {
      anchors.push(anchor)"
# Unknown-owner occurrences of one site id collapsed into one anchor.
mutant unresolved-collapsed src/scan/scan.mbt "      SiteAnchor::new(
        site=self.site,
        declaration=None,
        unresolved=self.identity(),
      )" "      SiteAnchor::new(site=self.site, declaration=None)"
# A record whose #cfg excludes the target still types its fields.
mutant record-gate-ignored src/resolve/resolve.mbt "        Record(target_gate~, ..) if target_gate.holds(workspace_target)
          is Some(false) => ()
" ""
# Evidence matches an unknown-owner site without its occurrence.
mutant evidence-site-unresolved-ignored src/evidence/evidence.mbt "      site.unresolved() == unresolved &&
" ""
# A malformed unresolved occurrence passed by the shared relation check.
# (Making only the compact site key lenient is an equivalent mutant: every
# reader runs the shared check first, so that branch is never reached.)
mutant relation-lenient-malformed src/dataset/validate.mbt "      Err(_) => push(\"has a malformed unresolved occurrence\")" "      Err(_) => ()"
# Compact findings read a candidate without the unresolved-occurrence
# relation that full validation checks.
mutant compact-skips-relation src/dataset/compact.mbt "  match unresolved_relation_errors(candidate) {
    [problem, ..] => raise InvalidJson(message=\"\\{what}: \\{problem}\")
    [] => ()
  }
" ""
# The legacy scan reply repeats a bare site id once per exact site.
mutant scan-reply-repeats-sites src/scan/json.mbt "    if !bare.contains(text) {
      bare.push(text)
    }" "    bare.push(text)"
rm -rf "$SRC"

# 8. Core before and after: the same scan by the build of <before commit>
# and by this build, compared.
C="$OUT/core"
mkdir -p "$C"
PRE="$SCR/closure-before"
rm -rf "$PRE"
mkdir -p "$PRE"
git archive "$BEFORE" | tar -x -C "$PRE"
cp -R "$REPO/.mooncakes" "$PRE/.mooncakes" 2> /dev/null
# Start from this tree's release build, so only what differs is rebuilt.
rsync -a "$REPO/_build/" "$PRE/_build/"
step_in "$PRE" 60-before-build moon build --target native --release
rm -rf "$SCR/core-before" "$SCR/core-after"
step_in "$REPO" 61-core-scan-before "$PRE/_build/native/release/build/cmd/rille/rille.exe" scan --module "$CORE" --package builtin --target native --profile evidence --out "$SCR/core-before" --format summary
step_in "$REPO" 62-core-scan-after "$EXE" scan --module "$CORE" --package builtin --target native --profile evidence --out "$SCR/core-after" --format summary
step_in "$REPO" 63-core-validate-after "$EXE" validate --db "$SCR/core-after"
step_in "$REPO" 64-core-compare python3 -I "$OUT/scripts/core_compare.py" "$SCR/core-before" "$SCR/core-after" builtin
step_in "$REPO" 65-core-call-transitions python3 -I "$OUT/scripts/call_transitions.py" "$SCR/core-before" "$SCR/core-after"
step_in "$REPO" 67-core-selected-declarations python3 -I "$OUT/scripts/core_compare.py" "$SCR/core-before" "$SCR/core-after" builtin --selected
step_in "$REPO" 66-core-dropped-still-excluded python3 -I "$OUT/scripts/dropped_check.py" "$HERE/core-recovery/dropped-entries.json" "$SCR/core-after"
cp "$S"/6[1-7]-*.stdout "$C/"
rm -rf "$PRE"

# Paths of this machine are replaced in every log.
for f in "$OUT/environment.txt" "$S"/* $(find "$OUT/gate" "$C" -type f); do
  sed -i '' -e "s#$CORE#<core-export>#g" -e "s#$SCR#<scratch>#g" -e "s#$REPO#<repo>#g" \
    -e "s#$CORE_GIT#<core-checkout>#g" -e "s#$HOME#~#g" "$f"
done
