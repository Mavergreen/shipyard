# placeholder-registered

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-preset-icons.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `app-icons-forced-decision-no-unopted-placeholders:1` (lines 2300–2300): ## App icons (forced decision — no unopted placeholders)
- `app-icons-forced-decision-no-unopted-placeholders:2` (lines 2302–2306): Every shipped app — **including the Sparkle updater** — must make an EXPLICIT icon decision. `mavericks_require_icon(TARGET t ICNS <path>)` and `mavericks_add_updater_app(… ICON <path>)` both FATAL at configure time if the icon is missing O
- `app-icons-forced-decision-no-unopted-placeholders:3` (lines 2308–2313): This gate exists because an agent-generated solid-colour stand-in once shipped in a product as if it were real artwork, waved off as a "minor" follow-up. **If you generate a placeholder icon, register its sha256 in `placeholder-icons.sha256
- `app-icons-forced-decision-no-unopted-placeholders:4` (lines 2315–2320): **Porthole presets' vendor icons.** A preset never ships its app's icon; it names where the user's Mac gets it: `ICON_URL` (a vendor-hosted PNG, fetched at install) and `ICON_GLOB` (the icon's path in the vendor's package, extracted from th
- `app-icons-forced-decision-no-unopted-placeholders:5` (lines 2322–2326): **A preset records what its accepted icon was, so a change is noticed and a replacement judged.** 1Password's `ICON_URL` began redirecting, then 404'd, and the check stayed red for 11 days with no record of what the old icon looked like; th
- `app-icons-forced-decision-no-unopted-placeholders:6` (lines 2327–2327): - `ICON_URL_FINGERPRINT`: sha256, difference hash, size and colour.
- `app-icons-forced-decision-no-unopted-placeholders:7` (lines 2328–2329): - `ICON_URL_SOURCE`: the closest icon in the vendor's package, or `none ...` when the web icon is another design.
- `app-icons-forced-decision-no-unopted-placeholders:8` (lines 2330–2335): - `ICON_URL_ARCHIVE`: a Wayback Machine capture, recorded only once its bytes match. These are derived data and links, never the vendor's PNG. Each run then warns, naming the accepted icon, on a redirect, new bytes, a substantial change, or

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
