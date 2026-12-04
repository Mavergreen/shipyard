# line-repo

State: implemented for lined scaffolds. A declared repository must end in the line derived from its root upstream version, and a configured GitHub origin must match. Changing the upstream line fails the scaffold check. Creating a remote repository, moving consumers and approving a rename are separate maintainer operations.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:31 (906–908)

Binding: Finding:  line-repo/retired-lines-dir: separately supported lines users pin independently each get their own repo, no folded track or lines directory.

> - **When upstream ships several concurrently-supported lines** users want independently (Go minors,
>   Node majors), each line is its own REPO — never a track folded into one `UPSTREAM_VERSION`, and
>   never a `lines/` directory either. See the next section.

### multiple-upstream-lines:2 (912–915)

Binding: Finding:  line-repo: single-line latest products keep one UPSTREAM_VERSION; multiple independently supported lines are separate products and repos.

> Most ports carry ONE upstream and its users always want the latest — a single `UPSTREAM_VERSION` is
> right, and this whole section does not apply. But some upstreams support **several lines at once**
> that users legitimately pin to independently — Go minors (`1.26.x`, `1.27.x`), Node majors (`24.x`,
> `26.x`), an LLVM release series. For those, **a line is a product, and a product is a repo.**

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

### multiple-upstream-lines:9 (961–961)

Binding: Finding:  line-repo: fork prior line into product-line repository.

> 1. Fork the previous line's repo as `<product>-<line>` (`golang-127`).

### multiple-upstream-lines:17 (975–975)

Binding: Finding:  line-repo: consumers manually migrate repo and short name only when their own bump needs new line.

> 9. Consumers move by hand, repo and short name, when one of their own bumps needs the line.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
