# build-equivalence

State: implemented for source-planned paired distributions and their declared
comparable artifact roles.

Implementation: `scripts/policy/equivalence-observation.sh`. Tier: artifact.

`produce` compares the source-selected packages, standalone archives and
programs through the shared `build-equivalence.sh` batch. It requires fresh
conformance observations for both sides and one matching reader profile,
binds the compared bytes, and checks deviation usage across the complete
batch. `verify` independently replays the comparison before accepting the
retained result. The native comparator preserves its two-input CLI and
difference output. The caller supplies the two build outputs and their
provenance. The comparator measures the artifacts without deciding where
either build ran or which producer a family should adopt.

The Recaulk `20261201.1` libraries from the published Linux-built package were
compared with a 10.9.5 build from release commit `1ade7d41` using Clang
`22.1.8-mavericks.35`, the 10.9 SDK and the pinned MacPorts sources. The main
static archive, C++ ABI export archive, Objective-C archive and system wrapper
dylib match byte for byte. The full `lib/` comparison through
`build-equivalence.sh` found one unexcused byte difference. The AppKit stand-in
dylib's `N_OSO` debug-map entry carries the absolute host build path, changing
its string table and UUID while preserving its interface. Two private relinks
of the same object with the linker's `-oso_prefix` option passed the shared
comparison and retained the local method symbols. The published package still
has the original debug-map path.
[Public Recaulk release run](https://github.com/Mavergreen/recaulk/actions/runs/46573190322)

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

### the-toolchain-one-product-default-target-10-9-x86-64:6 (325–328)

Binding: Finding:  merge-equivalence and merge-cost-recorded: compare installed bin between last pkgs; report backend cost and gate only >6h; build-equivalence compares merged x86_64 to last 10.9-hosted release.

> - **The proofs a merge needs, before it ships:** a diff of the installed `bin/` between the two
>   pkgs of the family's last release; a report of what the AArch64 backend costs the x86_64 slice in build time and size (a
>   report, not a gate, unless it breaks the 6-hour job cap); and `build-equivalence.sh` comparing the
>   merged x86_64 slice with the family's last 10.9-hosted release.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:2 (483–485)

Binding: Finding:  build-equivalence: every product establishes off-target build equivalence to 10.9 with shared facilities; no 10.9 CI build runner.

> The product must run on **10.9**, but **there is no 10.9 build runner in CI** — every project builds
> on Linux or a modern Mac. So each project MUST establish that that build equals one made on 10.9, via
> shipyard's facilities rather than trusting the runner:

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:3 (487–490)

Binding: Finding:  build-equivalence: same mavericks-x86_64 recipe and pinned SDK/floor across hosts; host mode must not select divergent recipe.

> - Build through the same preset (`mavericks-x86_64`) on every host, so a 10.9 build and a build
>   elsewhere are one recipe against the same pinned 10.9 SDK and floor — not two divergent paths.
>   `mavericks_build_mode` tells a script which host it is on (`mavericks` or `modern`), never which
>   recipe to run.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:7 (529–531)

Binding: Finding:  build-equivalence: when stronger proof fits, committed trusted 10.9 characterization artifact and/or 10.9 acceptance smoke; conditional, not universal mandatory artifact.

> - Where a stronger proof fits, keep a **characterization reference**: commit a trusted 10.9-built artifact
>   and compare the CI build against it (magic-trackpad2's kext characterization), and/or an emulated
>   smoke on real 10.9 in the acceptance job (see "Acceptance on real 10.9").

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:8 (560–566)

Binding: Finding:  backfill-forwarding: forward to system where available, exclude header-inline and data symbols; NEW backfill-api-behavior: match documented real API; build-equivalence and clang22-every-host for Recaulk cross-host bytes; NEW recaulk-clang-cycle-break: exclude clang22 pin from declared state and repackage trigger to prevent reciprocal releases.

>    Every back-fill defers to the system's implementation when the running macOS has one, through a
>    generated forwarding layer, so a back-fill source holds only the 10.9 implementation; header-inline
>    functions and data symbols are not forwarded. A back-fill matches the real API's documented behaviour;
>    a deviation is a bug. Recaulk builds with clang22 and the pinned SDK, and its Linux and native 10.9
>    builds are byte-identical. clang-22 ships Recaulk, so Recaulk keeps its clang22 pin out of its declared
>    state and its repackage trigger: a clang22 bump reaches Recaulk at its next release for another
>    reason, and the two never release each other.

### artifact-conformance-checked-at-package-time:27 (2696–2696)

Binding: Finding:  build-equivalence: moving host compares pkg/tree bytes/mode and Mach-O interface, scripts under .pkg/component/scripts; meta and one-sided paths never exempt; scoped bytes versus interface deviations with reason/revisit and unused fail, path normalization and rust/LLVM symbol hash rules, glob constraints, tool override/fetch precedence and known normalization collisions; revisit weekly reproduction or new difference class.

> **A product moving its build host proves equivalence with the tool (`build-equivalence`).** Run `sh "$SHIPYARD_SCRIPTS/build-equivalence.sh" [--repo DIR] A B`, where A and B are each a flat pkg or a staged payload tree, and `--repo DIR` is the directory whose `INGREDIENTS.md` supplies the entries (default `.`). A pkg's paths are relative to `/`, and each component's install scripts compare under `.pkg/<component identifier>/scripts/`; its PackageInfo and Distribution are not compared. The readers are the pinned clang22's `llvm-nm`, `llvm-otool` and `llvm-lipo`: `NM`, `OTOOL` and `LIPO` override them, else an installed clang22 or clang22-cross, else the tool fetches shipyard's pin with `fetch_clang22.sh`. It pairs files by path and compares two levels: `bytes` (the contents or the file mode differ; a mode difference prints `mode: A <octal>, B <octal>` beneath it) and `interface` (a Mach-O or archive whose exports, imports, linked dylibs, install name, rpaths, deployment target, SDK or section names differ). A `meta` difference (a symlink target or the executable bit) and a path in only one build (`only-a`, `only-b`) are never excusable. The product declares what remains in `INGREDIENTS.md`, under `## Conformance deviations`: `- build-equivalence:<glob>: <reason; revisit: ...>` excuses `bytes` differences on the matching paths, and `- build-equivalence-interface:<glob>: <reason; revisit: ...>` excuses `interface` differences too (and `bytes`). A glob is a shell `case` pattern over the normalised path relative to the install root, with `*` matching `/`: a `-<16 hex>.` in a file name reads `-H.` (`lib/libstd-H.rlib`), and in symbols rustc's `_rust_metadata_<crate>_<hash>` (1 to 16 hex digits, unpadded; the hash follows the last underscore) reads `_rust_metadata_<crate>_H`, LLVM's `_anon.<32 hex>.<n>` reads `_anon.H.<n>`, and LLVM's per-build `.llvm.<decimal>` suffix on any symbol reads `.llvm.N`; it cannot name a path holding a space or a colon (`deviations.sh` reads the glob as `[^ :]*`), so spell such a character `?` or `*`. A bare form, or a glob of nothing but wildcards, is refused. A broad `build-equivalence-interface:` glob excuses every interface change under it, so name the files it means. An entry that excuses nothing in the comparison **fails** as `unused`, so a fixed cause forces its entry out and each revisit trigger is mechanical. Crate-hash and legacy Rust symbol-hash normalisation can merge symbols from two versions of one crate, and `.llvm.N` two LLVM-promoted locals of one name; that is accepted. Revisit it when the weekly recurring reproduce check is designed (it calls this same tool), or when a difference arises that two levels cannot express.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
