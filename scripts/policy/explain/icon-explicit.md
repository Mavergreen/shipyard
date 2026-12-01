# icon-explicit

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-preset-icons.sh`. Tier: artifact.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:13 (2191–2196)

Binding: Finding: EXAMPLE builder invocation canonical sparkle-updater:12/:14: product/display/confirmation/key/version/pin/arch/icon/out options, one or both archs as decided.

>   ```sh
>   app="$(sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product <short> --display-name "<name>" \
>     --confirm-title "<title>" --confirm-body "<body>" --pubkey updater/ed25519_key.pub \
>     --version "$VERSION" --clang22-pin components/clang22 --arch x86_64 [--arch arm64] \
>     --generic-icon --out-dir "$OUT")"
>   ```

### app-icons-forced-decision-no-unopted-placeholders:2 (2302–2306)

Binding: Finding: icon-explicit: every shipped app/updater has explicit icon, missing or hash-registered placeholder fails configure unless explicit generic opt-in.

> Every shipped app — **including the Sparkle updater** — must make an EXPLICIT icon decision.
> `mavericks_require_icon(TARGET t ICNS <path>)` and `mavericks_add_updater_app(… ICON <path>)` both
> FATAL at configure time if the icon is missing OR is a **registered placeholder** — its sha256 is
> listed in shipyard's `scripts/placeholder-icons.sha256`. The one way to ship a generic/
> placeholder icon is the explicit opt-in `-DMAVERICKS_ALLOW_GENERIC_ICON=ON` (or `ALLOW_GENERIC`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
