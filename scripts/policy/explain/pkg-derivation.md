# pkg-derivation

State: implemented in the shared archive-to-package stage. It checks
the standalone archive, removes declared bundled requirements, restores
applications and their package links, and adds declared package-only
paths. The checker hands off its validated extraction with the archive
modes intact. Package writing applies its own payload normalization. Publication preserves unrelated stage files and rolls back its
new outputs if a move fails.

Use `--pkg-only SRC=DEST` for a package-only path such as an uninstall hook.
The derivation requires a vacant relative destination inside the archive
tree. The special case is the exact relative link to a required sibling
product at the root of its removed bundle. The derivation rejects other
replacements and additions inside removed bundles.

Implementation: `scripts/stage_pkg_from_archive.sh` and
`scripts/derive_pkg_tree.sh`. Tier: package-stage operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### standalone-archive:3 (2727–2729)

Binding: Finding:  archive-primary/pkg-derivation: archive primary, derive pkg in exactly three declared operations.

> **The archive is the primary artifact, and the pkg is derived from it** (ruling 2026-11-23). The
> derivation is three declared steps and nothing else, so what separates the two forms can be read
> without building either:

### standalone-archive:6 (2737–2738)

Binding: Finding:  pkg-derivation: add declared --pkg-only SRC=DEST paths only where archive has nothing.

The original instruction below predates the verified sibling-link case.

> 3. **Add the pkg-only paths**, `--pkg-only SRC=DEST`, where the archive has nothing: an uninstall
>    hook that names the install location, say.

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
