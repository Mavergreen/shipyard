# updater-identity

State: implemented. The updater builder checks the registry before provisioning tools. Its configure derives the bundle identity and feed, and the real build fixture examines both in the output bundle.

Existing or intended home: `scripts/build_updater.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:5 (2166–2183)

Binding: Finding: updater-identity/feed/release-assets-complete: derive bundle id/app/agent/feed from registry, reject caller NAME/BUNDLE_ID/FEED_URL and staging overrides, expose derived caller variables, attach short.xml every updater release and reject appcast.xml; no updater means no feed and empty appcast.

> - **An updater's identity is derived, never chosen.** From the product's registry line (`<short>
>   <pkg identifier> <repo>`), `product-name.sh` derives the bundle id `<pkg identifier>.updater`, the app
>   `Library/Application Support/Mavergreen/<short>-updater.app` (installed under `/`), the
>   update-check LaunchAgent `<pkg identifier>-updatecheck` (plist `<label>.plist`), and the feed
>   `https://github.com/Mavergreen/<repo>/releases/latest/download/<short>.xml`.
>   `mavericks_add_updater_app(PRODUCT <short> …)` builds the app with that bundle id and feed and refuses
>   `NAME`, `BUNDLE_ID` and `FEED_URL`. Its CMake target and the app it builds are both `<short>-updater`,
>   and the bundle id is also the updater's defaults (prefs) domain: product code that launches the
>   updater, names its app path or reads its defaults takes them from `MAVERICKS_UPDATER_TARGET` and
>   `MAVERICKS_UPDATER_BUNDLE_ID`, which `mavericks_add_updater_app` sets in the caller's scope (or from
>   `product-name.sh`), and never hardcodes them. `stage_product.sh --updater-app` stages it, refuses one built with
>   another identity, and refuses `--appcast`, `--app-dir` and `--agent-label`.
>   `sign_and_appcast.sh --product <short> --feed-dir dist` writes the feed as `dist/<short>.xml`, and
>   `publish-release.yml` attaches it with the other assets, publishing only after every upload, so
>   `/latest/` always has it. There is no `appcast.xml`: every release carries `<short>.xml` for every
>   updater its pkgs install, and `release-assets.sh` refuses the retired name. A product with no updater
>   has no feed, and its manifest's `appcast` is empty. Conformance's `updater` and `feed` checks hold
>   what ships to all of it.

### sparkle-updater:13 (2206–2211)

Binding: Finding: EXAMPLE builder invocation canonical sparkle-updater:12/:14: product/display/confirmation/key/version/pin/arch/icon/out options, one or both archs as decided.

>   ```sh
>   app="$(sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product <short> --display-name "<name>" \
>     --confirm-title "<title>" --confirm-body "<body>" --pubkey updater/ed25519_key.pub \
>     --version "$VERSION" --clang22-pin components/clang22 --arch x86_64 [--arch arm64] \
>     --generic-icon --out-dir "$OUT")"
>   ```

### where-a-product-may-install:11 (3173–3173)

Binding: Finding: updater/updater-identity: top-level SUFeedURL updater path/id/agent registry-derived and every updatecheck label matches; exception pkg filename.

> | `updater` | a Sparkle updater (a top-level bundle with `SUFeedURL`) is `Library/Application Support/Mavergreen/<short>-updater.app` with bundle id `<pkg identifier>.updater`; a pkg with an updater installs the LaunchAgent `<pkg identifier>-updatecheck`; every launchd Label containing `updatecheck` is that one | the pkg filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
