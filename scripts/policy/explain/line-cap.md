# line-cap

State: implemented for lined scaffolds. The native generator binds the root upstream version to a Renovate manager for that pin and a rule that caps its dependency at the next major or minor. The checked scaffold accepts patch updates within the line and rejects moving the root pin across its cap.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:27 (677–681)

Binding: Finding:  automerge-exception: swift LLVM branch example qualifies; golang allowedVersions cap is separate line policy, no unnecessary automerge exception.

> The live example: swift-toolchain gates minor/major Swift bumps because `LLVM_BRANCH` is
> `swift/release/<minor>` and must follow, which no regex can infer; left alone it builds the new Swift
> against the old LLVM build support and succeeds. By contrast golang needs no exception — the Renovate
> cap on `go-126` (`allowedVersions: "<1.27"`) already stops it, so a Go minor that needs a new line
> never reaches this repo's automerge at all; it becomes a new repo (`golang-127`) instead.

### multiple-upstream-lines:4 (921–933)

Binding: Finding:  line-repo/registry-line-identity: lined repo named product-line, root version and patches; derive line from UPSTREAM_VERSION and cap Renovate at next line; distinct short-name-derived identifier/updater/feed per line, latest release on line repo; ask before flag-day rename.

> **The shape.** A product whose line carries a version part is **lined**, and each line is a repo
> named `<product>-<line version>`: `Mavergreen/golang-126`, `Mavergreen/clang-22`,
> `Mavergreen/nodejs-24`. A product with no line version (`rust`) is not lined, so
> it stays in its own repo (`Mavergreen/rust`). Several products may share a line's repo
> (`clang-22` ships `clang22` and `libcxx22`). The line repo serves its line from the root:
> `UPSTREAM_VERSION` and `patches/` live there, the line is *derived* from `UPSTREAM_VERSION`, never a
> separate input, and Renovate caps the repo at the next line (`matchDepNames: ["go-126"]`,
> `allowedVersions: "<1.27"`). A lined product's pkg identifier is `dev.mavergreen.<product>.<short
> name>` (`product-name.sh check` enforces it), and its updater's bundle id, app, label and feed follow
> from its registry line, so two lines never share one. Every feed is
> `/releases/latest/download/<short name>.xml` on the line's own repo, whose newest release is always
> that line's, so no line needs a fixed per-line feed release. Renaming a line repo is a flag-day step
> and is asked for, never done in passing.

### multiple-upstream-lines:11 (965–965)

Binding: Finding:  line-cap: cap Renovate to next line.

> 3. Set the Renovate cap to the next line.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
