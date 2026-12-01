# release-assets-complete

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `.github/workflows/publish-release.yml`. Tier: workflow.

Source obligations (frozen skill at 49620af0):

- `publishing-a-release:1` (lines 1491–1491): ## Publishing a release
- `publishing-a-release:2` (lines 1493–1493): - **Publish with the shared workflow, never by hand.** A publish job is:
- `publishing-a-release:3` (lines 1494–1505): ```yaml publish: needs: [version-check, build] if: needs.build.outputs.publish == 'true' permissions: { contents: write } uses: Mavergreen/shipyard/.github/workflows/publish-release.yml@v1 with: version: "${{ needs.build.outputs.version }}"
- `publishing-a-release:4` (lines 1506–1507): `publish-release.yml` re-derives the version at the commit it publishes and refuses a mismatch, or a version with no committed notes, before any upload.
- `publishing-a-release:5` (lines 1508–1510): - **A repo's FIRST EVER release needs a README a human has read.** `publish-release.yml` refuses it while the README still carries the generated marker line — plain visible prose under the heading, not an HTML comment, so it renders on the 
- `publishing-a-release:6` (lines 1511–1516): ```markdown # <project> **This README has not been read or edited by a human yet.** Until it has, this project cannot cut its first release. ```
- `publishing-a-release:7` (lines 1517–1535): A new repo ships that line; a human reads the README, makes it say what the project is, and deletes it. The gate keys on the substring `not been read or edited by a human`, so the wording around it is yours. Only the first release is gated 
- `publishing-a-release:8` (lines 1537–1541): - Put the assets **and** `RELEASE_NOTES.md` in that artifact. The workflow regenerates `SHA256SUMS` (so drop any local `shasum` step), uses the notes as the Release body, and **fails if the notes are missing or empty**. An empty body is not
- `publishing-a-release:9` (lines 1542–1547): - **A product with nothing to attach publishes its notes alone: `assets: none`.** A GitHub Action (mavericks-vm) is consumed by its tag, so a tarball of its tree only duplicates GitHub's own source downloads. `with: { ..., assets: none }` k
- `publishing-a-release:10` (lines 1548–1549): - It publishes with `action-gh-release` (`tag_name` + `target_commitish`), which mints the tag inline. The dispatch-cut repos need that: a `GITHUB_TOKEN`-pushed tag triggers nothing.
- `publishing-a-release:11` (lines 1550–1565): - **A failed upload must not strand a draft.** `action-gh-release` creates the release as a *draft*, uploads, and publishes (minting the tag) only once every upload succeeds — and it does not retry a failed upload. golang's `1.26.8-maverick
- `publishing-a-release:12` (lines 1566–1571): - **A repo that ships the tooling publishes itself with the commit under test, not with `@v1`.** shipyard's own `release.yml` reaches `publish-release.yml` and `scan-for-key.yml` by a local `uses:` path, and pins their inner checkout to the
- `an-existing-tag-refuses-the-publish:1` (lines 1573–1573): ### An existing tag refuses the publish
- `an-existing-tag-refuses-the-publish:2` (lines 1575–1578): Any existing tag refuses the publish, with no exception for the run's own tag. Two runs can derive the same version and both build it; the loser publishes nothing and re-dispatches, since the version is already baked into its pkg and appcas

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
