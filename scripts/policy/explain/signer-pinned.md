# signer-pinned

State: implemented for the default Ed25519 signing and verification tools.

Before signing, `sign_and_appcast.sh` uses
`scripts/fetch_ed25519_tools.sh DIR` to resolve the default tool pair without a
private key. The resolver reads the single `ed25519.pin` version, checks the
host's exact release asset against that release's `SHA256SUMS`, and stages
physical `ed25519-sign` and `ed25519-verify` files in a new private directory.
Linux selects its x86_64 tarball. The other branch reads the package's installed
namespace through the shared portable reader. A missing or linked tool fails
selection.

`scripts/policy/installer-signer.sh` checks a captured package using macOS
Installer trust and compares the leaf signer with the exact pinned identity.
It reports the SHA-256 of the verified bytes. The adapter has fixture coverage
and native unsigned-package rejection. The official Swift 6.4.2 macOS
installer passed the exact Swift Open Source leaf check on macOS. Its observed
SHA-256 was `0a7d8489900d21dbf5f0187cb570e646a4c0226d0ddef2cbde8c7f54dfe79736`.
The Swift consumer still uses its own verifier. [Swift installer signing](https://www.swift.org/install/macos/package_installer/) [Swift 6.4.2 package](https://download.swift.org/swift-6.4.2-release/xcode/swift-6.4.2-RELEASE/swift-6.4.2-RELEASE-osx.pkg)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:33 (238–238)

Binding: Use shared EdDSA signing/appcast generation with the fetched signer.

> | `sign_and_appcast.sh` · `gen_appcast.sh` | EdDSA-signs + renders the appcast (fetches `ed25519-sign` via `gh`) | rolling your own signing |

### renovate-automerge:23 (661–662)

Binding: Finding:  signer-pinned/fetch-verified: signature plus stable signer identity when upstream lacks published checksums; do not conflate signature and digest.

> - **Verify by signature** where upstream publishes no checksums file: swift-toolchain checks the
>   swift.org `.pkg` against its **signer identity**, which is stable across releases.

### verifying-the-fetched-upstream-deviation-axis:6 (2087–2087)

Binding: Finding: signer-pinned/source-verified: verify signature and signer identity when upstream signs artifacts.

> | signed artifacts | signature/identity (verifies a version that doesn't exist yet) | swift-toolchain → Apple installer signer |

### sparkle-updater:18 (2232–2238)

Binding: Finding: signer-pinned/portable-readers: shared Sparkle fetch and signer from ed25519 pin verified SHA256SUMS, Linux tarball or other-host pkg via stevedore, fail missing Linux asset; trust verifier portable.

> - `mavericks_add_updater_app()` self-fetches the Sparkle framework at configure time; signing/appcast use
>   the shared `sign_and_appcast.sh`. **The signer is per-host, and signing may run on Linux.** With no
>   `--signer` it takes `ed25519-sign` and `ed25519-verify` from the ed25519 release `ed25519.pin` names,
>   verified against that release's `SHA256SUMS`: the `linux-x86_64` tarball on Linux, the `.pkg` (read by
>   stevedore, no `pkgutil`) elsewhere. A pin older than the first release with a tarball fails on Linux,
>   naming the asset. `assert_update_trusted.sh` reads pkgs with stevedore too, so the whole signing step,
>   trust check included, runs on either host.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
