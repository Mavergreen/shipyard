# toolchain-single-product

State: implemented for the stable Clang release asset inventory.

Existing or intended home: `scripts/lipo-merge-tree.sh`. Tier: artifact.

Clang `22.1.8-mavericks.37` still publishes `clang22` and `clang22-cross` as
different package identities and installation prefixes. A local merge of their
paired `bin/` trees proves those binaries can coexist in one prefix. The two
released package identities remain distinct.

Run `sh scripts/policy/toolchain-release-assets.sh RELEASE_JSON CLANG22_APPCAST`
with the retained public release record and its `clang22.xml` asset. The
checker binds the release to the registered repository, compares the feed's
bytes with the published digest, and matches its enclosure to the single
Clang installer by release tag, asset name and size. It requires the plain
universal macOS archive and rejects host-specific Clang assets. The separately
registered libc++ package and the Linux host archive may accompany it.
The published `.37` release fails the inventory check. Installed commands,
presets, and merged toolchain producer provenance require separate evidence.
[Published Clang release](https://github.com/Mavergreen/clang-22/releases/tag/22.1.8-mavericks.37).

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
