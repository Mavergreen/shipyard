# archive-primary

State: implemented for the family archive-first shell release recipe and paired artifacts.

Run `shipyard-check --dist` with the complete release distribution. This result
requires both the tracked archive-first release route and matching package
bytes. The family shape uses `packaging/build-pkg.sh` and a tracked
`packaging/<short>.standalone-bundled` file.

Artifact conformance measures one standalone archive with a canonical same-stem
package. The package must contain the product's physical manifest with the same
version. The product's bundled list must be a regular file in the selected Git
commit and match the checked-out source. The check derives the tree with the
package's measured requirements, compares its surviving file bytes, normalized
modes, and link destinations, and checks that each removed dependency is absent
or linked by its canonical relative path to the separately installed product.

The retained Brotli 1.2.1, FreeType 2.15.0, HarfBuzz 15.2.0, and libpng 1.6.59
pairs passed this measurement. The retained Shaderc 2026.4 and OpenAL Soft 1.25.2
archives were refused by the shared standalone verifier before comparison. Their
bundled `deps/libcxx22/lib/libc++abi.1.dylib` declares the install name of the
separately installed libcxx22 product. The verified exception permits the
library's own derived install location within each archive's product tree.

For the family shell recipe, run `scripts/policy/workflow/archive-recipe.sh
ROOT OUTPUT` to inspect the tracked release workflow and
`packaging/build-pkg.sh`. It binds the required package step and shared
publisher's artifact to one archive, one derived stage, matching `--requires`
arguments, and the package written from that stage. This checks the authored
route. The paired artifact measurement checks the resulting bytes independently.

Multiple architecture archives for one package, noncanonical package names,
archives without a paired package, and package-first migration remain open.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:3 (2727–2729)

Binding: Finding:  archive-primary/pkg-derivation: archive primary, derive pkg in exactly three declared operations.

> **The archive is the primary artifact, and the pkg is derived from it** (ruling 2026-11-23). The
> derivation is three declared steps and nothing else, so what separates the two forms can be read
> without building either:

### standalone-archive:7 (2740–2750)

Binding: Finding:  archive-primary/pkg-derivation: stage archive then validate before deriving pkg tree, restore applications and absolute pkg bin links, reject undeclared bundle/missing bundle/path collision, failure leaves no output.

> - **Archive first, then the pkg.** Stage the tree and its apps in a root holding nothing else and
>   archive it with `sh "$SHIPYARD_SCRIPTS/stage_standalone.sh" ROOT SHORT VERSION ARCH dist/<archive>`.
>   Then `sh "$SHIPYARD_SCRIPTS/stage_pkg_from_archive.sh" --repo . --requires <each> [--pkg-only
>   SRC=DEST]... dist/<archive> packaging/<short>.standalone-bundled STAGED_ROOT` runs
>   `check-standalone-archive.sh` on the archive and goes no further unless it passes, has
>   `derive_pkg_tree.sh` make `STAGED_ROOT/usr/local/mavergreen/<short>/`, and puts each app back at
>   `Applications/<Name>.app`, its `bin/` link absolute again. `STAGED_ROOT` is what `stage_product.sh
>   --stage` and `build_component_pkg.sh --root` take, as before. `derive_pkg_tree.sh [--requires
>   SHORT[>=FLOOR]]... [--pkg-only SRC=DEST]... STANDALONE_TREE BUNDLED_LIST OUT_TREE` also runs alone;
>   a bundle that is not a declared requires, a bundled path the tree lacks, or a pkg-only path the tree
>   already has fails, and a failed run leaves no output. codex-cli is the worked example.

### standalone-archive:8 (2751–2759)

Binding: Finding:  archive-primary/legacy-grandfather-burndown: new adoption archive-first, existing pkg-first migrates next release; report old flow not yet fail; reopen if unchanged pkg cannot derive.

> - **New adopters go archive-first; a product already shipping pkg-first converts at its next
>   release.** Until then pkg-first keeps working: `stage_standalone.sh STAGED_PKG_ROOT ...` reads the
>   root `stage_product.sh` filled for the pkg, leaving out the manifest, the updater, its LaunchAgent
>   and anything else staged outside the tree, and naming what it left out. `artifact-facts.sh` emits a
>   `standalone-flow <archive> archive-first|pkg-first` fact, archive-first when the repo declares
>   `packaging/<short>.standalone-bundled`; conformance names a pkg-first archive and does not fail it
>   yet. **Revisit** when a product's pkg cannot be reproduced unchanged by the derivation (static
>   dependencies linked into its binaries, say): that product declares it, and the rule is reopened
>   rather than bent.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
