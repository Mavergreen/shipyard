# toolchain-fat-host

State: the scoped check covers the primary Clang driver. Full host tool
inventory and build provenance remain open.

Contract: One toolchain product carries x86_64 host binaries built for 10.9 with SDK10.9 and arm64 host binaries built for11.0 with SDK11.3, the same target set, and a10.9.5 package floor.

Intended home: `scripts/check-artifact-conformance.sh`.

Run `sh scripts/policy/toolchain-fat-driver.sh --report MERGED.pkg X86_64_STAGE ARM64_STAGE`
with the two trusted thin build prefixes. The check reads the packaged `clang`
entry point, verifies that both actual `clang-22` executable slices preserve
the thin input bytes and match the pinned deployment and SDK, and compares the
installed LLVM `Targets.def` with both staged declarations. It reads the
10.9.5 distribution floor and both host architectures from the package. The
report binds the selected package and the two measured slices by SHA-256. The
staged target declarations establish the configured target set supplied with
the thin builds. The check does not execute the targets or establish where the
stages were built.

Published Clang `22.1.8-mavericks.37` has two separate installer distributions.
The typed check fails each split distribution independently before inspecting
the supplied build stages. The native distribution admits only x86_64 at
10.9.5 and the cross distribution
admits only arm64 at 11.0. A local merge of their `bin/` trees preserves both
host slices and their SDK stamps. The installed LLVM `Targets.def` lists X86
alone in the native package and X86 plus AArch64 in the cross package. A merged
package with a common target set remains to be produced.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:4 (315–319)

Binding: Finding:  toolchain-single-product: no host-suffixed identities, preserve plain prefix/id/feed/updater/archive; NEW toolchain-fat-host: fat host binaries x86_64 10.9 SDK10.9 and arm64 11.0 SDK11.3, same target set, pkg floor 10.9.5.

> **One toolchain is one product.** No product, prefix, command, archive or preset is named for the host
> it runs on. The merged product keeps the plain name's identity (`clang22`: its prefix, identifier,
> feed, updater and standalone archive name). Its host Mach-O are fat: x86_64 at 10.9 with the 10.9 SDK,
> arm64 at 11.0 with the 11.3 SDK, both configured with the same target set. The pkg's floor is the
> x86_64 slice's, 10.9.5; no arm64 Mac runs below 11.0. Download size roughly doubles, accepted.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
