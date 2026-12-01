# ingredient-changes-reported

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `.github/workflows/repackage-on-ingredient-bump.yml`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `consuming-a-mavergreen-toolchain-auto-propagation:1` (lines 1977–1977): ## Consuming a Mavergreen toolchain + auto-propagation
- `consuming-a-mavergreen-toolchain-auto-propagation:2` (lines 1979–1983): A repo built WITH another MM product (e.g. the go126 toolchain) pins it in a **file** (not workflow env), e.g. `components/golang/version`, tracked by a Renovate customManager (`github-releases` on `Mavergreen/golang`). Renovate bumps the p
- `consuming-a-mavergreen-toolchain-auto-propagation:3` (lines 1985–1987): - **Download the toolchain asset prefix-tolerantly.** golang's cross `.pkg` was renamed `go126-` → `golang-` at 1.26.5-mavericks.1. Read the pinned release's `SHA256SUMS` and accept EITHER prefix (try `golang-…`, fall back to `go126-…`) so 
- `consuming-a-mavergreen-toolchain-auto-propagation:4` (lines 1988–1990): - **Auto-propagation via the shared reusable workflow (dispatch, NOT tag).** A toolchain bump alone does NOT auto-cut a consumer release: the consumer's own auto-cut is driven by ITS upstream (N=1), not a dependency. To ship the rebuilt pro
- `consuming-a-mavergreen-toolchain-auto-propagation:5` (lines 1991–1998): ```yaml on: { push: { branches: [main], paths: [ <ingredient pin files, e.g. components/golang/version> ] } } jobs: repackage: permissions: { actions: write } # dispatch release.yml — reusable perms can't be elevated by the callee uses: Mav
- `consuming-a-mavergreen-toolchain-auto-propagation:6` (lines 1999–2007): The reusable workflow decides "ingredient changed and not the own upstream?" and, if so, **dispatches** the consumer's `release.yml` via `gh workflow run … -f local_release=true`. It does NOT push a tag: a `GITHUB_TOKEN`-pushed tag can't tr
- `consuming-a-mavergreen-toolchain-auto-propagation:7` (lines 2008–2018): - **Name that caller `.github/workflows/repackage-on-ingredient-bump.yml`.** The notes generator reads the caller to learn this repo's ingredient pins, and the conventional path wins outright — a repo that names it something else falls thro
- `consuming-a-mavergreen-toolchain-auto-propagation:8` (lines 2019–2024): - **In a committed-`VERSION` repo, derive the repackage's N from TAGS, not from `VERSION`.** A dispatch-cut version is published without being committed back (the tag is minted by `action-gh-release` via `tag_name` + `target_commitish`), so
- `consuming-a-mavergreen-toolchain-auto-propagation:9` (lines 2025–2043): - **Say which ingredient moved.** A repackage exists to ship a new input, so its notes must name that input — "rebuilt with the current ingredients (see components/)" tells a reader nothing. `ingredient-notes.sh <prev-tag> <pin>...` renders
- `consuming-a-mavergreen-toolchain-auto-propagation:10` (lines 2044–2050): - **Track every trackable ingredient; document the ones you can't.** An ingredient with neither a Renovate customManager nor a written reason is a silent staleness hole — the product ships built from an input nobody is watching. Give each r

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
