# sdk-framework-link-restoration

State: implemented at the SDK fetch boundary.

The fetcher checks the archive digest and completes framework enumeration before
publishing the SDK. A flattened copy is replaced by a relative link only after
its mode and contents match the target. The SDK fixture covers mismatched modes
and bytes, existing Apple links, unchanged stubs, and the opt-in settings sibling.
The install-action cache fixture checks that changes to either the pin or the
fetch script invalidate its cache key.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sdk-pinning-checked-on-what-ships:12 (2399–2414)

Binding: No stub-to-tbd conversion or changed SDK file content. Narrow explicit exception restores Apple framework links over byte-identical mirror copies. Preserve opt-in SDKSettings sibling overlay,11.3 no-op, exit trigger and cache identity.

> **The SDK stays as Apple shipped it, on every host.** `fetch_sdk.sh` never converts the 10.9 SDK's
> `MH_DYLIB_STUB` libraries to `.tbd`. Stubs are the one form every family linker reads: lld reads both
> forms, but CLT 6.2's ld64-241.9 can't read `.tbd`. Stubs are also the one form that links to the same bytes
> everywhere: lld orders a `.tbd`'s exports by name and a stub's in export-trie order, so the two forms give
> different symbol tables. It used to convert wherever tapi existed, which meant only on a modern Mac, so
> that host alone linked C differently from 10.9 and Linux (measured 2026-10-13). The cost is that Apple's
> ld from Xcode 15 on warns once per stub it reads, but the family links with lld. The pinned SDK is never
> modified (clang22's `setup-sdk` verifies the tree against the archive). Restoring Apple's framework links
> over byte-identical copies (some mirrors' archives flatten them) is the only change `fetch_sdk.sh` makes,
> and it changes no file's content. Swift needs an `SDKSettings.json` that Apple's 10.9 SDK lacks (swiftc reads the SDK version only from the JSON), so with
> `MAVERICKS_SDK_SETTINGS_JSON=1` `fetch_sdk.sh` prints a sibling, `<cache>/with-sdk-settings-json/MacOSX10.9.sdk`:
> symlinks to the pinned SDK's entries plus that file (`shipyard_sdk_settings_json`, the three keys LLVM's
> `DarwinSDKInfo` needs). The 11.3 SDK ships its own, so the opt-in is a no-op for arm64. The sibling is
> interim until `setup-sdk` accepts the file in the pinned SDK. A cache key for the
> fetched SDK covers `fetch_sdk.sh` as well as `sdk-pins.sh`, so a change to what the fetch produces never
> restores a stale SDK.
