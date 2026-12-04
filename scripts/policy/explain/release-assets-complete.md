# release-assets-complete

State: implemented for the shared reusable publisher.

Runner: `scripts/policy/workflow/publisher-retry.sh`. Tier: workflow.

Every publish attempt requires the selected artifact to pass the shared
asset and versioned notes preparation. The approved notes file supplies
the body and every selected upload path must match. Checksums are generated
and checked against the selected files by default. Release asset names use
the family's plain basenames so GitHub's filename normalization preserves the
names in the checksum file. [GitHub release asset API](https://docs.github.com/en/rest/releases/assets#upload-a-release-asset).

Notes-only publication
needs one reasoned declaration from the caller's checked-out commit, still
checks the body and attaches no assets. Existing checksum files are
discarded from the upload selection. The shared artifact gate checks the
contents and product identity of the supplied feeds before publication.

```sh
sh scripts/policy/workflow/publisher-retry.sh --contract release-assets-complete --workflow .github/workflows/publish-release.yml --out /tmp/publisher-assets.tsv
```

Evidence: `tests/policy-publisher-assets-test.sh` executes the production
asset preparation step over disposable artifacts and checks publication
eligibility and upload inputs. `tests/release-assets-test.sh` verifies asset
selection and refusals, including deprecated and unsigned feed files.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### publishing-a-release:8 (1552–1556)

Binding: Finding: release-assets-complete/notes-required: artifact contains assets and nonempty RELEASE_NOTES.md; shared publisher regenerates SHA256SUMS and uses notes as release body.

> - Put the assets **and** `RELEASE_NOTES.md` in that artifact. The workflow regenerates `SHA256SUMS`
>   (so drop any local `shasum` step), uses the notes as the Release body, and **fails if the notes are
>   missing or empty**. An empty body is not a degraded release, it is the defect this removes: tailscale
>   shipped one on every release — including hand-tagged ones that had a committed notes file — and
>   swift-runtime set no body at all, because that wiring was per-repo.

### publishing-a-release:9 (1557–1562)

Binding: Finding: release-assets-complete: assets:none only with reasoned release-assets deviation, keep notes checks, omit SHA256SUMS, refuse extra artifacts; default required fails no assets.

> - **A product with nothing to attach publishes its notes alone: `assets: none`.** A GitHub Action
>   (mavericks-vm) is consumed by its tag, so a tarball of its tree only duplicates GitHub's own source
>   downloads. `with: { ..., assets: none }` keeps every notes check, makes no `SHA256SUMS`, and refuses
>   an artifact that holds anything besides the notes. The default, `required`, is unchanged: an
>   artifact with no assets still fails, because for every other product that is a broken build. Say
>   so as a deviation in INGREDIENTS.md (`release-assets: none`, with its reason).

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
