# package-install-floor

State: implemented. The shared writer stamps the product archive's installer
minimum. Conformance reads the actual Distribution and requires 10.9.5 unless
a package-scoped deviation explains its different minimum. Every Distribution
must declare an installer minimum. Bare component packages are assessed
through their appcast minimum under `compat-floor`.

Home: `scripts/set_install_floor.sh` and `scripts/check-artifact-conformance.sh`.
Fixture: `tests/policy-artifact-package-layout-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:32 (237–237)

Binding: Use shared component/floor operations, not native packagers or manual Distribution edits; product install floor is 10.9.5.

> | `build_component_pkg.sh` · `set_install_floor.sh` | builds a component `.pkg`; stamps the 10.9.5 install floor on a product `.pkg` (see "Seam hosts", below) | `pkgbuild`, `productbuild`, editing the pkg Distribution |

### the-toolchain-one-product-default-target-10-9-x86-64:4 (315–319)

Binding: Finding:  toolchain-single-product: no host-suffixed identities, preserve plain prefix/id/feed/updater/archive; NEW toolchain-fat-host: fat host binaries x86_64 10.9 SDK10.9 and arm64 11.0 SDK11.3, same target set, pkg floor 10.9.5.

> **One toolchain is one product.** No product, prefix, command, archive or preset is named for the host
> it runs on. The merged product keeps the plain name's identity (`clang22`: its prefix, identifier,
> feed, updater and standalone archive name). Its host Mach-O are fat: x86_64 at 10.9 with the 10.9 SDK,
> arm64 at 11.0 with the 11.3 SDK, both configured with the same target set. The pkg's floor is the
> x86_64 slice's, 10.9.5; no arm64 Mac runs below 11.0. Download size roughly doubles, accepted.

### artifact-conformance-checked-at-package-time:10 (2595–2595)

Binding: Finding:  version-scheme/identifier/bundle-id/launchd-label/install-path/manifest/base/sdk-pin/cxxabi-single: enforce declared version shape, family identifiers/layout/base order, archive floor10.9.5, pinned per-slice SDK and single C++ runtime; split into atomic contracts.

> | Siblings | the version has the shape of the scheme `## Versioning` declares (`<upstream>-mavericks.N` with none; see "Versioning"); pkg identifier, top-level bundle identifiers and launchd Labels under `dev.mavergreen.*`; installed files only where the family installs, with a manifest and the base component first (see "Install layout and identity", below); a product archive declares the 10.9.5 floor; every shipped Mach-O slice records its arch's pinned SDK (see "SDK pinning"); no shipped Mach-O carries or loads a second C++ runtime (below) |

The checkout `packager-shared` check covers consumer producer calls.
