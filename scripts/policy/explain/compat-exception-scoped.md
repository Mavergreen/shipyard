# compat-exception-scoped

State: implemented through the shared declaration parser, build guard,
and final artifact conformance. Scoped SDK declarations select paths and
excuse the SDK and deployment metadata checks. Scoped C++ runtime
declarations also supply a reason and retirement condition. The parser
recognizes the existing `Exit when` and `Retire with` prose alongside
the documented `exit:` form.

Implementation: `scripts/deviations.sh`, `scripts/assert_binary_compatible.sh`,
and `scripts/check-artifact-conformance.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sdk-pinning-checked-on-what-ships:17 (2425–2429)

Binding: Finding: compat-exception-scoped: prebuilt/build-only sdk-pin reason and payload/archive path glob, no space/colon; bare form applies release-wide only if intended.

> - Prebuilt third-party files and build-only files that are never installed go under INGREDIENTS.md
>   `## Conformance deviations` as `- sdk-pin:<glob>: <reason>`. The glob matches the path in the pkg
>   payload, or the path inside the archive for a shipped tarball. It cannot contain a space (write `*`
>   for one, as in `Application*Support`) or a colon. A bare `- sdk-pin: <reason>`, with no glob,
>   excuses the rule for **every** file in the release: use it only when that is what you mean.

### sdk-pinning-checked-on-what-ships:18 (2430–2434)

Binding: Finding: compat-exception-scoped: guard matches CLI path and deviations root; leading */ globs cover build and payload paths, * spans slash.

> - The compat guard honours the same globs at build time. It matches each glob against the path exactly
>   as its command line gives it, and reads INGREDIENTS.md from `MAVERICKS_DEVIATIONS_ROOT` (default: the
>   current directory; `mavericks_assert_binary_compatible` passes `CMAKE_SOURCE_DIR`). **Write each glob
>   with a leading `*/`**, as in `- sdk-pin:*/lib/libswiftCore.dylib: <reason>`, so that one glob matches
>   both the payload path and the staged or build path the guard sees. `*` spans `/`.

### sdk-pinning-checked-on-what-ships:19 (2435–2436)

Binding: Finding: compat-exception-scoped: SDK exception only minos/SDK, not arches/imports/ObjC; malformed fails both guard and packaging.

> - An excuse covers the minos/SDK rule only. The guard still checks the file's arches and its post-10.9
>   imports and its Objective-C sends (by list, or measured when opted in). A malformed entry fails the guard, as it fails packaging.

### artifact-conformance-checked-at-package-time:24 (2686–2687)

Binding: Finding:  compat-exception-scoped/cxxabi-single: deliberate second runtime requires installed-path scoped cxxabi glob reason and exit.

> - **A deliberate copy is declared**, scoped to the installed path:
>   `- cxxabi:<glob>: <reason>; exit: <how it goes away>`. The failure message prints the line to add.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
