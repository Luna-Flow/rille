# config design

## Design goal

A package's files depend on the target (floating has `_js` and `_nonjs`
variants of the same functions), and its aliases come from its `moon.pkg`.
`config` reads both so that the resolver sees exactly one definition per
name for the chosen target.

## Constraints

- `moonbitlang/moon_config` is imported here only; its types do not leave
  the package (`TargetCondition` replaces its expressions).
- Pure: the texts are given, the executable reads the files.

## Design decisions

### Unknown conditions are recorded, not guessed

A condition of a form rille does not know is not guessed: the file is read
for every target and its name is recorded in `unknown_targets`. The resolver
marks every definition from such a file, and the walk puts the mark
(`target_unknown` in the JSON) on the calls that resolve to it or are
ambiguous because of it.

## Boundaries

No `moon.work`, no `.json` manifests, no `supported_targets`.
