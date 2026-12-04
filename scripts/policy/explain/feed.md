# feed

State: implemented. The artifact tier compares updater and manifest feed settings
against the product registry. The final inventory must carry the derived feed for
each installed updater. Feed enclosures must name a package with a registered
updater, and retired `appcast*.xml` names fail. A named package or feed with a
recorded deviation can receive an exemption. The before-sign phase can defer
a feed explicitly declared in the source-bound release plan.

Existing or intended home: `scripts/check-artifact-conformance.sh`. Tier: artifact.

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

### the-manifest-product-mavergreen-plist:11 (2926–2926)

Binding: Finding:  manifest-generated/feed: appcast from registry when updater staged, otherwise empty; reject --appcast.

> | `appcast` | the registry | the product's feed (`product-name.sh feed <product>`) when it stages an updater, else empty; `--appcast` is refused |

### where-a-product-may-install:12 (3174–3174)

Binding: Finding: feed: derived URL and short.xml per installed updater, unsigned stand-in when no signing, manifest appcast matches presence; deviation pkg or feed filename.

> | `feed` | an updater's `SUFeedURL` is `https://github.com/Mavergreen/<repo>/releases/latest/download/<short>.xml`; the dist carries `<short>.xml` for every updater its pkgs install (a build that does not sign runs `stand-in-feeds.sh`, which stages an unsigned stand-in); a manifest's `appcast` is that feed when the pkg ships an updater and empty when not; a feed describing a product's pkg is named `<short>.xml` | the pkg filename, or the feed's filename |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
