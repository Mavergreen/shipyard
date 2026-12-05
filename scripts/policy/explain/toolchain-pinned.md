# toolchain-pinned

State: implemented for source-bound shared toolchain inputs in an authored
release workflow.

The reusable family conventions workflow's `linux-preflight` input runs the
same `sh scripts/check-linux-preflight.sh` that can inspect a checkout locally.
The rule checks compiler fetch directory operands, supported shell installer
substitutions, and shared install action inputs that read a prior same-job
pin output. For each verified use it requires a regular tracked release pin
and one Renovate `github-releases` manager targeting the registry's repository.
Recaulk must come from the shared preset with no duplicate local manager.

Runtime toolchain selection, release checksum verification and the effective
Renovate service configuration require their own evidence. The source check
covers the shared fetch and install operations it can identify in the authored
workflow. Product-specific shell indirection and uninspected reusable jobs
are outside that source scope.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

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

### consuming-a-mavergreen-toolchain-auto-propagation:2 (1994–1998)

Binding: Finding: ingredient-tracked/toolchain-pinned: pin consumed product in tracked file with Renovate github-releases, not workflow env; recaulk manager comes from shared preset, no local duplicate.

> A repo built WITH another MM product (e.g. the go126 toolchain) pins it in a **file** (not workflow env),
> e.g. `components/golang/version`, tracked by a Renovate customManager (`github-releases` on
> `Mavergreen/golang`). Renovate bumps the pin; the green-gated build rebuilds the product with the new
> toolchain and automerges. A pin on `components/recaulk/version` is tracked by the shared preset; add no
> repo-local manager. Two things to wire deliberately:

### sparkle-updater:6 (2184–2188)

Binding: Finding: updater-clang22/toolchain-pinned: same updater function across Linux/Mac, pin clang22 Renovate and verify release SHA256SUMS, fetch host toolchain root.

> - **The updater builds with clang22 on every host, Linux and Mac alike, through the same function.**
>   Pin clang22 in `components/clang22/version` (a Renovate `github-releases` manager on
>   `Mavergreen/clang-22`); its Linux archive is verified against that release's own `SHA256SUMS`, so
>   the version is the only pin. `CL="$(sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" components/clang22)"`
>   prints the toolchain root for this host, fetched, verified and cached:

See `tests/policy-toolchain-pins-test.sh` and `tests/policy-linux-preflight-test.sh`
for source fixtures and shared local and CI entry-point coverage.
