# Release checklist — rille 0.0.4

Maintainer-approved workflow for releasing the `Luna-Flow/rille` module and the
independent `rille` Agent Skill. **Do not run the publish steps until the
maintainer approves.** Releases are immutable: never overwrite an existing
version; if a version already exists, stop and report it.

## 0. Prerequisites (verify once)

- [ ] `moon login` has produced a valid `credentials.json` (Mooncakes API
      token, not a login JWT) in `${MOON_HOME:-$HOME/.moon}`.
- [ ] `moon publish --dry-run` passes the server identity check. A `403 User
      mismatch` means the module owner does not match the authenticated user;
      stop and resolve the namespace before publishing.
- [ ] The authenticated account owns the `Luna-Flow` namespace on
      mooncakes.io. Verify the account name before publishing; do not infer
      ownership.
- [ ] `git rev-parse HEAD` is the reviewed commit and the tree is clean.

## 1. Final CI and packaging checks

```bash
moon fmt
moon check --target all --deny-warn
moon test --target native --deny-warn
moon test --target wasm --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target js --deny-warn
moon build --target wasm --release src/cmd/rille
moon package --list
# real WASM CLI smoke test under moonrun policies, analysis dir outside the module root
mbtx evaluation/release-0.0.4/wasm-smoke.mbtx
```

- [ ] `moon info` runs (or is recorded `NOT_RUN` with the exact refusal).
- [ ] The WASM policy smoke test exits 0: permitted reads and the permitted
      write pass, and the denied write and denied read both exit with code 3.
- [ ] `moon package --list` shows no `skill/`, `evaluation/`, `testdata/`,
      `scripts/`, `review-*.md`, `Rille-*.md`, `implementation-report.md`, or
      `justfile` (they are excluded by `.moonignore`).
- [ ] The skill bundle passes local format checks: `SKILL.md` at the root,
      `name: rille`, a nonblank description, no symlinks/credentials, total
      under the limits.

## 2. Publish the module

```bash
moon publish
```

- [ ] Record the published `Luna-Flow/rille@0.0.4` coordinate.

## 3. Verify the published executable from a clean environment

```bash
moonx --experimental-policy "$POLICY" Luna-Flow/rille/cmd/rille@0.0.4 version
```

- [ ] `rille 0.0.4` is printed.
- [ ] Run one inventory and one findings command from the Skill's documented
      examples against a real dataset, with the dataset outside the module
      root.

## 4. Publish the Skill

```bash
moonx moonbit-community/skills \
  --moon-home "${MOON_HOME:-$HOME/.moon}" \
  publish ./skill --version 0.0.4
```

- [ ] Output is `Published OWNER/NAME@VERSION`; keep the returned coordinate.

## 5. Verify the published Skill

```bash
moonx moonbit-community/skills download Luna-Flow/rille@0.0.4 \
  --extract ./release-verification
```

- [ ] The download verifies the SHA-256 and archive structure.
- [ ] `SKILL.md` and `references/` match the prepared `skill/` contents.
- [ ] Execute the documented `version`, `inventory`, `scan`, `findings`, and
      `inspect` examples under the bundled policies.

## 6. Verify marketplace visibility

- [ ] The skill appears on the marketplace detail page with version `0.0.4`.

## 7. Record the GitHub Release and coordinates

- [ ] Create the GitHub Release for `0.0.4` and record the publication
      coordinates in `RELEASE-REPORT.md`.

## Failure handling

| Situation | Action |
| --- | --- |
| `moon publish` rejects a duplicate version | Stop; the release already exists. Do not attempt to overwrite. |
| Skills `publish` returns HTTP 409 | Download the existing version and inspect it; use a new version only for changed content. |
| Download SHA-256 / archive failure | Stop and report the coordinate and error; do not bypass verification. |
| Upload interrupted with unknown result | Inspect the detail page or download the exact version to determine state; stop retries until the state is clear. |
