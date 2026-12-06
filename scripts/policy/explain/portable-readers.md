# portable-readers

State: implemented in the native package reader behind `pkg_read.sh`.
Its portable fixtures expand packages, select components, read manifest
fields and compare package facts. The base fixture and packaged-helper
tests use the same reader to stage and exercise real installer payloads.

The ordinary artifact collector uses the shared Mach-O readers on macOS and
Linux. Explicit `LIPO`, `OTOOL` and `NM` values take precedence. An explicit
LLVM reader can supply a sibling LLVM tool. Otherwise macOS uses `lipo` and
`otool`, and prefers an installed clang22's `llvm-nm` when available. Linux
looks for the LLVM tools in the installed clang22 toolchains and then on
`PATH`. On macOS without Command Line Tools, point the overrides to the
product-pinned LLVM tools. A required missing reader stops the fact stream
and names the missing command on standard error.

Existing or intended home: `scripts/install-products.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:6 (102–105)

Binding: Updater builds with clang22 on all three hosts; package tests use the portable reader and include Linux postinstall/uninstall with STEVEDORE.

>   The updater is no exception: `build_updater.sh` builds it on Linux, a modern Mac and 10.9 alike
>   ("The updater builds with clang22"). Package tests read the pkg with `pkg_read.sh` (`list`, `facts`,
>   `plist`, `payload`), never `pkgutil`, `lsbom` or PlistBuddy, so they run on Linux too.
>   The package test runs in full on Linux, uninstall included: export `STEVEDORE` (from `fetch_stevedore.sh`) and the pkg's postinstall and `$ROOT/usr/local/bin/mavergreen --root "$ROOT" uninstall SHORT` read the manifest with it.

### shipyard-consume-its-facilities-never-hand-roll-them:37 (242–242)

Binding: Use pkg_read for all listed package operations across hosts; no native package readers or hand-rolled payload extraction in package tests.

> | `pkg_read.sh` | a family `.pkg` read the same way on every host: `expand`, one component's `payload`, its `list` (the format of `lsbom -p fmug`), the manifest's `plist` keys, and `facts` (identifiers, versions, install-location, `hostArchitectures`, the OS floor, scripts) | `pkgutil`, `lsbom` or PlistBuddy in a package test, or a hand-rolled `gzip -dc Payload \| cpio` |

### shipyard-consume-its-facilities-never-hand-roll-them:39 (244–244)

Binding: Fetch pinned release package verified against its release SHA256SUMS, select registry-derived component identifier and extract freshly through portable pkg_read on 10.9/Linux.

> | `fetch_product_pkg.sh` | one component of a pinned Mavergreen release's `.pkg` (`librecaulk.a` out of Recaulk's, say), verified against that release's `SHA256SUMS`, picked by the identifier the registry gives its short name, extracted afresh through `pkg_read.sh`; runs on 10.9 and Linux | `pkgutil --expand-full` (absent on 10.9), or a per-repo copy of this fetch |

### shipyard-consume-its-facilities-never-hand-roll-them:40 (246–259)

Binding: Portable stevedore seams use staged tree/args/shared epoch; builds export that epoch, no-Git/outside-repo callers set epoch/root. Root cache home, override isolation, pinned binary/network behavior and off-macOS Mach-O tool overrides stay explicit.

> **Seam hosts.** `build_component_pkg.sh`, `set_install_floor.sh`, `build-base-component.sh`,
> `package-system-replace.sh` and the pkg readers (`artifact-facts.sh`, `fetch_product_pkg.sh`)
> run on any host, through stevedore, the C packager that `fetch_stevedore.sh` fetches at the version
> `scripts/stevedore.pin` names. None of them needs `pkgbuild`, `productbuild`, `pkgutil` or `PlistBuddy`, or a
> macOS host. A pkg's bytes depend only on the staged tree, the arguments and the mtime. The mtime is
> `SOURCE_DATE_EPOCH`, else the commit time of `$MAVERICKS_ROOT` when that is a git work tree, else the current
> directory's repo (saying on stderr which one), else the seam fails (`source-date-epoch.sh`). A product's own build exports that same value as `SOURCE_DATE_EPOCH` too: vendored builds stamp the clock otherwise (OpenSSL's `mkbuildinf.pl`, through `openssl-src` or its own Configure, writes "built on: <date>" and so a new LC_UUID), and build-equivalence reports the difference as bytes. A 10.9 box
> without the Command Line Tools has no git, so a caller there sets `SOURCE_DATE_EPOCH`; one that runs a seam
> from outside the product repo sets `SOURCE_DATE_EPOCH` or `MAVERICKS_ROOT`. `MAVERICKS_ROOT` must be exported to reach the seams; a bare shell variable does not. As root (euid 0, so `sudo` too)
> `fetch_stevedore.sh` caches in root's own home (from the passwd entry, not the caller's `$HOME`) unless `STEVEDORE_CACHE` is given. Reading a Mach-O
> off macOS takes `LIPO`, `OTOOL` and `NM` overrides (`macho-slices.sh`, `macho-cxxabi.sh`). The seams fetch stevedore over the
> network on first use, cached, unless `STEVEDORE` names a binary of the pinned version;
> `STEVEDORE_RELEASES` and `STEVEDORE_CACHE` replace its source and cache, and the product's
> `MAVERGREEN_RELEASES` and `MAVERGREEN_PKG_CACHE` never reach it.

### a-rust-product-builds-on-linux:7 (1223–1223)

Binding: Finding: portable-readers: use fetch_rust/fetch_product_pkg/pkg_read instead of pkgutil expansion on Linux.

> | `pkgutil --expand` + `tar` of a toolchain pkg (`build/fetch-rust.sh`) | `fetch_rust.sh`, `fetch_product_pkg.sh`, `pkg_read.sh` |

### a-rust-product-builds-on-linux:8 (1224–1224)

Binding: Finding: portable-readers: use stevedore plist or pkg_read plist in place of Mac plist tools on Linux.

> | `plutil`, `PlistBuddy` | `stevedore plist get`, `pkg_read.sh plist` |

### a-rust-product-builds-on-linux:9 (1225–1225)

Binding: Finding: cargo-env-targeted/portable-readers: clang22 llvm Mach-O tool overrides on Linux instead of native Mac binaries.

> | `otool`, `lipo`, `nm`, `ar`, `strip`, `install_name_tool` | `$OTOOL`, `$LIPO`, `$NM`, `$AR`, `$STRIP`, `$INSTALL_NAME_TOOL` (clang22's `llvm-*`, which `cargo-env.sh` sets) |

### a-rust-product-builds-on-linux:16 (1247–1250)

Binding: Finding: portable-readers: off Mac Mach-O readers default clang22 llvm tools, never GNU ar/nm; cargo-env-targeted: arm64 entry waits on aarch64 Rust stdlib.

> Off macOS, shipyard's own Mach-O readers default to clang22's `llvm-*` even with none of those
> variables set, and never to the host's GNU `ar` or `nm`, which cannot read Mach-O and mangle Darwin
> archives whose members share a name. `cargo-env.sh --arch arm64` is the arm64 entry point ("arm64 is
> built on Linux", below); it waits on rust shipping the aarch64 standard library.

### sparkle-updater:18 (2232–2238)

Binding: Finding: signer-pinned/portable-readers: shared Sparkle fetch and signer from ed25519 pin verified SHA256SUMS, Linux tarball or other-host pkg via stevedore, fail missing Linux asset; trust verifier portable.

> - `mavericks_add_updater_app()` self-fetches the Sparkle framework at configure time; signing/appcast use
>   the shared `sign_and_appcast.sh`. **The signer is per-host, and signing may run on Linux.** With no
>   `--signer` it takes `ed25519-sign` and `ed25519-verify` from the ed25519 release `ed25519.pin` names,
>   verified against that release's `SHA256SUMS`: the `linux-x86_64` tarball on Linux, the `.pkg` (read by
>   stevedore, no `pkgutil`) elsewhere. A pin older than the first release with a tarball fails on Linux,
>   naming the asset. `assert_update_trusted.sh` reads pkgs with stevedore too, so the whole signing step,
>   trust check included, runs on either host.

### artifact-conformance-checked-at-package-time:3 (2575–2577)

Binding: The ordinary Mach-O collector honors the shared host-specific reader selection and explicit overrides. A needed missing reader stops collection and names the missing command on stderr.

> **Run artifact conformance on macOS or Linux.** Set `LIPO`, `OTOOL` or `NM` to select the
> Mach-O readers. Without overrides, macOS uses `lipo` and `otool` and prefers an installed clang22's
> `llvm-nm` when available. Linux looks for LLVM readers in an installed clang22 toolchain and then on
> `PATH`. On a Mac without the Command Line Tools, set the overrides to the pinned LLVM tools.
> A missing reader stops a scan that needs it and names the missing command. Run this example from
> the product checkout with its `components/clang22` pin:

### artifact-conformance-checked-at-package-time:4 (2579–2584)

Binding: Finding: EXAMPLE shell facts/checker canonical artifact-conformance-checked-at-package-time:3; reader overrides pinned clang, pipeline requires completion contract later.

> ```sh
> CL="$(sh build/fetch-clang22.sh)"
> export LIPO="$CL/bin/llvm-lipo" OTOOL="$CL/bin/llvm-otool" NM="$CL/bin/llvm-nm"
> facts="$(sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" "$DIST" "$VER")"
> printf '%s\n' "$facts" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"
> ```

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
