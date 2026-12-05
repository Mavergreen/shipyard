# bundled-requires

State: implemented for paired archive-first standalone and package artifacts.

The distribution gate uses the committed `packaging/<short>.standalone-bundled`
list, the matching archive, and the package's installed volume and manifest.
Staging and measurement share the same bundle declaration reader. Every listed
product must appear in the package's requirements. The package must drop the
listed tree and any empty parents left by the removal. A canonical relative
link to the corresponding installed sibling product can replace the removed
tree.

Use `shipyard-check --dist` to measure the release distribution. The
`bundled-requires` result describes the paired artifacts. For the independent
build-time Recaulk check, see `single-resolved-product`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### one-copy-of-a-product-per-build:2 (2069–2077)

Binding: Finding: single-resolved-product/bundled-requires: only pin-selected copy visible; detect second and fail with fix; bundled copy leads, consumers add no second include/library path, update via bundler pin; revisit legitimate simultaneous copies.

> When two copies of one Mavergreen product are both visible to a build, the build uses only the copy its
> pins chose. A product never stacks with another copy of itself. A product that detects a second copy
> fails loudly and names the fix; it never picks one silently. A product that bundles another (clang22
> ships Recaulk) leads with its bundled copy: its consumers add no include or library path for the
> bundled product, and they get newer copies by bumping the bundling product's pin.
> Evidence: iterm built with clang22 plus `-isystem /usr/local/mavergreen/recaulk/include/recaulk` while
> clang.cfg already added the bundled overlay. The overlays' guarded `#include_next` made the second copy
> swallow the SDK's `sys/cdefs.h`, leaving `__BEGIN_DECLS` undefined (2026-11-28).
> Revisit trigger: a product legitimately needs two copies of itself visible at once.

### standalone-archive:4 (2731–2733)

Binding: Finding:  bundled-requires: packaging/<short>.standalone-bundled records SHORT PATH pairs, drop each bundled tree path and empty parent directories for pkg.

> 1. **Drop the bundled requirements.** `packaging/<short>.standalone-bundled` has one `SHORT PATH` line
>    per requirement the archive carries in its tree (PATH relative to `<short>-<version>/`); the pkg
>    leaves each out, with any directory that leaves empty. An empty list bundles nothing.

### standalone-archive:5 (2734–2736)

Binding: Finding:  bundled-requires/install-requires: every bundled short is declared requirement, same requires given to derivation and stage_product.

> 2. **Keep `requires`.** Every bundled SHORT must be one of the product's `requires`, since the pkg
>    installs that product instead of carrying it; the same `--requires` go to the derivation and to
>    `stage_product.sh`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
