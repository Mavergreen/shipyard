# no-clt-native

State: implemented for declared Mavericks workflow shell source review.

Run `native-guest-tools.sh ROOT` against a Git checkout to measure both guest
tool rules against the same tracked snapshot. Exit 1 reports a measured
violation. Exit 2 reports an unavailable or indeterminate measurement. The
report identifies the snapshot and carries the per-rule results.

Existing or intended home: `scripts/check-shell-portability.sh`. Tier: operation.

The native guest source reader traces literal tracked shell scripts, including direct executable paths without a suffix, rejects
explicit system CLT stubs and Developer tool paths, and blocks an unqualified
stock tool if its PATH
identity cannot be established. Dynamic shell operands, inline shell commands,
and eval also block the static result. Runtime tool resolution, external build
commands and complete stock guest execution evidence remain open.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-compiler-clang22-on-every-host:2 (277–286)

Binding: Finding: clang22-every-host and no-clt-native: host-specific pinned clang22 and llvm tools, no Xcode/CLT tools; NEW clang-default-config: librecaulk tail before -lSystem, Recaulk-free probes use --no-default-config, never .bin or stripped flags.

> **Products build with clang22 on every host, and nothing a build needs comes from the Command Line
> Tools.** `fetch_clang22.sh` gives the host's clang22: the pinned Linux archive at `/usr/local/mavergreen/clang22` on Linux, `clang22-cross`
> on a modern Mac until clang-22 merges, `clang22` on 10.9. Its `clang.cfg` is part of the compiler: it places
> `librecaulk.a` at the tail of the inputs, before the driver's `-lSystem`, so a Recaulk fix to a 10.9
> function (posix_spawn; pselect in 20261107.1) reaches every product at its next build, with no
> per-product plumbing. A link that must stay Recaulk-free (a toolchain's own test fixtures, a probe)
> passes `--no-default-config` (through rustc, `-C link-arg=--no-default-config`) rather than stripping
> flags or calling the driver's `.bin` directly. clang22's `llvm-*` tools stand in for Xcode's: no `xcrun`, no Command Line Tools
> `ld64`, `libtool`, `ar`, `otool`, `lipo` or `nm`, on any host. This is the step toward a family-owned
> distribution that replaces the Command Line Tools.

### the-build-must-also-run-natively-on-10-9:7 (380–387)

Binding: Finding:  no-clt-native/source-tarball-pinned: no git or Xcode stubs absent CLT; pinned source tarballs and clang22 llvm readers. objc-send-proof: strict analyzer fetched/built from verified pins and unavailable prereq fails exit 4, never skip; preserve opt-in and explicit tool overrides.

> - **No git, and none of Xcode's tools, unless the Command Line Tools are installed.** 10.9's own
>   `/usr/bin/git`, `otool`, `lipo`, `nm`, `strings`, `ar`, `libtool`, `ranlib`, `install_name_tool`,
>   `make` and `clang` are stubs that need them (Xcode 6.2's, which takes an Apple ID to download). A
>   native build that must not need them fetches its sources with `fetch_pinned_source.sh`, and reads
>   Mach-O with mavericks-clang-22's `llvm-otool`, `llvm-lipo`, `llvm-nm` and `llvm-strings` (the compat
>   guard takes them as `OTOOL`, `LIPO`, `NM` and `STRINGS`). Opted in (`MAVERGREEN_OBJC_STRICT=1`), the guard's Objective-C analyzer is built on first use with the pinned mavericks-clang-22 package (fetched and verified, never installed) and Drydock's pinned, SHA-256-verified commit tarball, so a guarded native build needs neither git nor the Command Line Tools; a prerequisite it cannot fetch or verify makes the guard fail (exit 4), never skip. The OS itself has `curl` (7.30, TLS that
>   reaches GitHub), `tar` (bsdtar 2.8.3, which reads `.tar.gz` and `.tar.xz`), `patch`, `shasum` and
>   `python` 2.7.

### acceptance-on-real-10-9:11 (2538–2544)

Binding: Finding:  no-python-native/no-clt-native/target-suites: stock guest lacks python3 and git/Mach-O CLT tools; argument-dependent bare shell test exits77, helper actual /usr/local/bin path, export pinned llvm tool overrides.

> **Known traps on stock 10.9:** there is no `python3`; `git` is a CLT stub, so no `git ls-files`; and
> a test that needs arguments only ctest passes must exit 77 without them, not 1, since
> `run-repo-tests.sh` runs every `tests/*.sh` bare. The `mavergreen` helper is
> `/usr/local/bin/mavergreen`, not under `/usr/local/mavergreen/bin` (longboat's first VM run, 2026-10-19).
> `otool`, `lipo`, `nm` and `strings` are CLT stubs there too: export clang22's `llvm-otool`, `llvm-lipo`,
> `llvm-nm` and `llvm-strings` as OTOOL, LIPO, NM and STRINGS, which the compat guard and shipyard's
> Mach-O scripts read (clang-22's first VM run, 2026-10-19).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
